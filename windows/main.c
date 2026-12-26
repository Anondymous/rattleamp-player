/* Rattleamp.exe: what the desktop shortcut starts. It plays the sound, as Linux's own way to Windows' speakers
 * crackles.
 *
 * It starts the player inside Linux (wsl.exe, hidden), reads the player's messages from that program's
 * standard output, plays the sound through Windows (WASAPI, shared mode, woken by Windows), and writes a
 * report to its standard input 50 times a second. It has no window and no console, opens no file, no
 * network and no registry key, and takes no arguments.
 *
 * Three threads, each of which waits in one place only:
 *   main     starts everything, then sends the reports and watches for the player ending;
 *   reader   letters_read: from the pipe to the ring, and what the player asks for;
 *   sound    turn_plan: from the ring to Windows.
 * Everything that counts bytes is in the other files here, which have no Windows in them. */
#define COBJMACROS
#define INITGUID
#include <windows.h>
#include <initguid.h>
#include <audioclient.h>
#include <avrt.h>
#include <mmdeviceapi.h>
#include <stdatomic.h>

#include "letters.h"

#ifndef AUDCLNT_STREAMFLAGS_AUTOCONVERTPCM
#define AUDCLNT_STREAMFLAGS_AUTOCONVERTPCM 0x80000000
#endif
#ifndef AUDCLNT_STREAMFLAGS_SRC_DEFAULT_QUALITY
#define AUDCLNT_STREAMFLAGS_SRC_DEFAULT_QUALITY 0x08000000
#endif
#ifndef CHILD
#define CHILD L"wsl.exe -d Ubuntu --cd ~ -e rattleamp-app/start music"
#define CHILD_IN_SYSTEM32 1
#endif
#define DEVICE_MS 100
#define REPORT_MS 20
/* After sleep, headphones without a wire can take some seconds to come back. */
#define DEVICE_PATIENCE_MS 5000

static struct ring ring;
static SRWLOCK lock = SRWLOCK_INIT;
static struct asked asked;        /* Under the lock. */
static struct wire_report status; /* Under the lock. */
static HANDLE from_player, to_player, wake, room;
static atomic_int ending; /* How the messages ended. Set before the reader's thread ends. */

static void say_trouble(uint32_t what, HRESULT detail) {
    AcquireSRWLockExclusive(&lock);
    status.trouble = what, status.detail = (uint32_t)detail;
    ReleaseSRWLockExclusive(&lock);
}

static BOOL send_report(void) {
    uint8_t bytes[WIRE_REPORT_SIZE];
    DWORD count;
    AcquireSRWLockShared(&lock);
    wire_report(bytes, &status);
    ReleaseSRWLockShared(&lock);
    return WriteFile(to_player, bytes, sizeof bytes, &count, NULL) && count == sizeof bytes;
}

/* The player can't be told, because it isn't there (yet). */
static void give_up(const wchar_t *why) {
#ifndef QUIET /* For a test that nobody watches. */
    MessageBoxW(NULL, why, L"Rattleamp", MB_OK | MB_ICONERROR);
#else
    (void)why;
#endif
    ExitProcess(1);
}

static size_t read_player(uint8_t *to, size_t size) {
    DWORD count = 0;
    return ReadFile(from_player, to, (DWORD)size, &count, NULL) ? count : 0;
}
static void lock_asked(void) { AcquireSRWLockExclusive(&lock); }
static void unlock_asked(void) { ReleaseSRWLockExclusive(&lock); }
static void wake_sound(void) { SetEvent(wake); }
static void wait_for_room(void) { WaitForSingleObject(room, 50); }

static DWORD WINAPI reader(void *unused) {
    (void)unused;
    static const struct host host = {read_player, lock_asked, unlock_asked, wake_sound, wait_for_room};
    atomic_store(&ending, letters_read(&host, &ring, &asked));
    return 0;
}

/* The sound device. Only the sound thread touches these. */
static IMMDeviceEnumerator *devices;
static IAudioClient *client;
static IAudioRenderClient *output;
static IAudioStreamVolume *volume;
static wchar_t *device_name;
static UINT32 capacity;
static HANDLE wanted;
static struct turn turn;
static int64_t refused_since = -1; /* -1 while the device works. */

static void close_device(void) {
    if (volume) IAudioStreamVolume_Release(volume);
    if (output) IAudioRenderClient_Release(output);
    if (client) IAudioClient_Stop(client), IAudioClient_Release(client);
    if (device_name) CoTaskMemFree(device_name);
    volume = NULL, output = NULL, client = NULL, device_name = NULL, capacity = 0;
    turn_stopped(&turn);
    turn.dry = false, turn.volume_set = false;
}

/* Windows' name for the default sound device, or NULL if there is none. The caller frees it. */
static wchar_t *default_device(IMMDevice **device) {
    wchar_t *name = NULL;
    if (FAILED(IMMDeviceEnumerator_GetDefaultAudioEndpoint(devices, eRender, eConsole, device))) return NULL;
    if (FAILED(IMMDevice_GetId(*device, &name))) name = NULL;
    if (!name) IMMDevice_Release(*device);
    return name;
}

/* Switching from one device to another can take a moment. So the player only hears of trouble if it goes on. */
static void refused(uint32_t what, HRESULT detail) {
    int64_t now = (int64_t)GetTickCount64();
    close_device();
    if (refused_since < 0) refused_since = now;
    if (now - refused_since >= DEVICE_PATIENCE_MS) say_trouble(what, detail);
}

static void open_device(uint32_t rate) {
    close_device();
    IMMDevice *device;
    device_name = default_device(&device);
    if (!device_name) return refused(WIRE_NO_DEVICE, 0);
    WAVEFORMATEX format = {
        .wFormatTag = WAVE_FORMAT_PCM, .nChannels = 2, .nSamplesPerSec = rate, .nAvgBytesPerSec = rate * WIRE_FRAME,
        .nBlockAlign = WIRE_FRAME, .wBitsPerSample = 16};
    HRESULT result = IMMDevice_Activate(device, &IID_IAudioClient, CLSCTX_ALL, NULL, (void **)&client);
    IMMDevice_Release(device);
    if (SUCCEEDED(result))
        result = IAudioClient_Initialize(client, AUDCLNT_SHAREMODE_SHARED,
                                         AUDCLNT_STREAMFLAGS_EVENTCALLBACK | AUDCLNT_STREAMFLAGS_AUTOCONVERTPCM |
                                             AUDCLNT_STREAMFLAGS_SRC_DEFAULT_QUALITY,
                                         DEVICE_MS * 10000, 0, &format, NULL);
    if (SUCCEEDED(result)) result = IAudioClient_SetEventHandle(client, wanted);
    if (SUCCEEDED(result)) result = IAudioClient_GetBufferSize(client, &capacity);
    if (SUCCEEDED(result)) result = IAudioClient_GetService(client, &IID_IAudioRenderClient, (void **)&output);
    if (SUCCEEDED(result)) result = IAudioClient_GetService(client, &IID_IAudioStreamVolume, (void **)&volume);
    if (FAILED(result)) return refused(WIRE_DEVICE_REFUSED, result);
    refused_since = -1;
    say_trouble(WIRE_FINE, 0);
}

/* Whether Windows' default device is still the one that is open. */
static BOOL device_is_current(void) {
    IMMDevice *device;
    wchar_t *name = default_device(&device);
    if (!name) return FALSE;
    BOOL same = device_name && lstrcmpW(name, device_name) == 0;
    IMMDevice_Release(device);
    CoTaskMemFree(name);
    return same;
}

/* Does what turn_plan says, and tells `turn` what of it was done. */
static HRESULT do_turn(const struct todo *todo, uint64_t end) {
    HRESULT result = S_OK;
    if (todo->volume) {
        float sides[2] = {turn.left / (float)WIRE_FULL_VOLUME, turn.right / (float)WIRE_FULL_VOLUME};
        if (FAILED(result = IAudioStreamVolume_SetAllVolumes(volume, 2, sides))) return result;
    }
    if (todo->stop) {
        if (FAILED(result = IAudioClient_Stop(client))) return result;
        turn_stopped(&turn);
    }
    if (todo->frames) {
        BYTE *to;
        if (FAILED(result = IAudioRenderClient_GetBuffer(output, todo->frames, &to))) return result;
        /* From here on the sound is out of the ring, whether Windows then takes it or not. */
        size_t taken = ring_take(&ring, end, to, (size_t)todo->frames * WIRE_FRAME) / WIRE_FRAME;
        turn_gave(&turn, (uint32_t)taken);
        SetEvent(room);
        if (FAILED(result = IAudioRenderClient_ReleaseBuffer(output, (UINT32)taken, 0))) return result;
    }
    if (todo->start) {
        if (FAILED(result = IAudioClient_Start(client))) return result;
        turn_started(&turn);
    }
    return result;
}

/* Empties the device for a jump, or closes it if the sound has another rate now. */
static HRESULT do_jump(const struct todo *todo, uint64_t point) {
    ring_drop_to(&ring, point);
    SetEvent(room);
    if (todo->open) close_device();
    if (!client) return S_OK;
    HRESULT result = IAudioClient_Stop(client);
    return FAILED(result) ? result : IAudioClient_Reset(client);
}

/* One turn of the sound thread. */
static HRESULT play(int64_t now, bool *jumped) {
    HRESULT result;
    UINT32 padding = 0;
    /* The ring's end is read before what was asked. So if no new Start shows, every byte before that end belongs to
     * the jump that is playing. */
    uint64_t end = ring_end(&ring);
    AcquireSRWLockShared(&lock);
    struct asked copy = asked;
    ReleaseSRWLockShared(&lock);
    if (client && FAILED(result = IAudioClient_GetCurrentPadding(client, &padding))) return result;
    uint64_t waiting = copy.starts != turn.starts ? 0 : ring_waiting(&ring, end) / WIRE_FRAME;
    struct todo todo = turn_plan(&turn, &copy, waiting, padding, capacity, now);
    *jumped = todo.drop;
    if (todo.drop) return do_jump(&todo, copy.point);
    return client ? do_turn(&todo, end) : S_OK;
}

static DWORD WINAPI sound(void *unused) {
    (void)unused;
    turn_first(&turn);
    HRESULT result = CoInitializeEx(NULL, COINIT_MULTITHREADED);
    if (SUCCEEDED(result))
        result = CoCreateInstance(&CLSID_MMDeviceEnumerator, NULL, CLSCTX_ALL, &IID_IMMDeviceEnumerator, (void **)&devices);
    if (FAILED(result)) {
        say_trouble(WIRE_DEVICE_REFUSED, result);
        return 0;
    }
    DWORD task = 0;
    AvSetMmThreadCharacteristicsW(L"Pro Audio", &task); /* Without it, it just runs less urgently. */
    int64_t looked = -TURN_LOOK_MS;
    uint32_t rate = 0;
    for (;;) {
        HANDLE either[2] = {wanted, wake};
        WaitForMultipleObjects(2, either, FALSE, turn_wait(&turn));
        int64_t now = (int64_t)GetTickCount64();
        bool jumped = false;
        do {
            if (FAILED(play(now, &jumped))) {
                close_device();
                break;
            }
        } while (jumped);
        /* For another rate, at once. Or else once a second: headphones may have been plugged in or pulled out. */
        if (turn.open && (turn.rate != rate || now - looked >= TURN_LOOK_MS)) {
            rate = turn.rate, looked = now;
            if (!client || !device_is_current()) {
                open_device(rate);
                SetEvent(wake); /* To go on without a wait. */
            }
        }
        AcquireSRWLockExclusive(&lock);
        status.jump = turn.jump, status.heard = turn.heard, status.gaps = turn.gaps;
        ReleaseSRWLockExclusive(&lock);
    }
}

int WINAPI wWinMain(HINSTANCE instance, HINSTANCE previous, PWSTR arguments, int show) {
    (void)instance, (void)previous, (void)arguments, (void)show;
    SECURITY_ATTRIBUTES inherited = {.nLength = sizeof inherited, .bInheritHandle = TRUE};
    HANDLE player_out, player_in, nowhere;
    wake = CreateEventW(NULL, FALSE, FALSE, NULL), room = CreateEventW(NULL, FALSE, FALSE, NULL);
    wanted = CreateEventW(NULL, FALSE, FALSE, NULL);
    nowhere = CreateFileW(L"NUL", GENERIC_WRITE, FILE_SHARE_READ | FILE_SHARE_WRITE, &inherited, OPEN_EXISTING, 0, NULL);
    if (!wake || !room || !wanted || nowhere == INVALID_HANDLE_VALUE
        || !CreatePipe(&from_player, &player_out, &inherited, 65536) || !CreatePipe(&player_in, &to_player, &inherited, 65536)
        /* The player gets one end of each pipe, and not ours. */
        || !SetHandleInformation(from_player, HANDLE_FLAG_INHERIT, 0) || !SetHandleInformation(to_player, HANDLE_FLAG_INHERIT, 0))
        give_up(L"Windows couldn't make the pipes for Rattleamp.");

    wchar_t program[MAX_PATH + 16] = L"", command[] = CHILD;
#ifdef CHILD_IN_SYSTEM32
    /* Only Windows' own wsl.exe, never one from the folder that this is in or from the PATH. */
    UINT length = GetSystemDirectoryW(program, MAX_PATH);
    if (length == 0 || length >= MAX_PATH) give_up(L"Can't find Windows' own folder.");
    lstrcatW(program, L"\\wsl.exe");
#endif
    STARTUPINFOW how = {.cb = sizeof how, .dwFlags = STARTF_USESTDHANDLES,
                        .hStdInput = player_in, .hStdOutput = player_out, .hStdError = nowhere};
    PROCESS_INFORMATION player;
    if (!CreateProcessW(program[0] ? program : NULL, command, NULL, NULL, TRUE, CREATE_NO_WINDOW, NULL, NULL, &how, &player))
        give_up(L"Can't start Linux (wsl.exe). Is the Windows Subsystem for Linux installed?");
    CloseHandle(player_in), CloseHandle(player_out), CloseHandle(nowhere), CloseHandle(player.hThread), CloseHandle(player.hProcess);

    HANDLE messages = CreateThread(NULL, 0, reader, NULL, 0, NULL);
    if (!messages || !CreateThread(NULL, 0, sound, NULL, 0, NULL)) give_up(L"Windows couldn't start Rattleamp's threads.");
    /* The reports. When the messages end, or the player stops taking reports, this ends too, and the sound with it. */
    while (WaitForSingleObject(messages, REPORT_MS) == WAIT_TIMEOUT && send_report()) {}
    /* If the player is gone, its messages end by themselves. If one of its helpers still holds the pipe, they may not. */
    WaitForSingleObject(messages, 1000);
    if (WaitForSingleObject(messages, 0) == WAIT_OBJECT_0) {
        if (atomic_load(&ending) == NEVER_BEGAN)
            give_up(L"Rattleamp didn't start inside Linux.\n\nRun install.cmd again. If that doesn't help, open a terminal "
                    L"and run:\nwsl -d Ubuntu --cd ~ -e rattleamp-app/rattleamp music");
        if (atomic_load(&ending) == NOT_A_MESSAGE) {
            say_trouble(WIRE_BAD_MESSAGE, 0);
            send_report();
            ExitProcess(1);
        }
    }
    ExitProcess(0);
}
