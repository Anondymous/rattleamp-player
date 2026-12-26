/* For the Wine smoke test only: plays the player's part as a Windows program. It greets, starts jump 7, sends
 * half a second of sound, and saves the reports that come in the next second and a half as "reports.bin".
 * With the word "bad" it sends nonsense after the greeting instead, and with "nothing" some text and no greeting, as
 * wsl.exe does when it can't start the player. */
#include <windows.h>
#include <stdint.h>
#include <string.h>

static HANDLE out;
static void give(const void *bytes, DWORD size) { DWORD n; WriteFile(out, bytes, size, &n, NULL); }

int main(int count, char **arguments) {
    out = GetStdHandle(STD_OUTPUT_HANDLE);
    HANDLE in = GetStdHandle(STD_INPUT_HANDLE);
    HANDLE file = CreateFileA("reports.bin", GENERIC_WRITE, 0, NULL, CREATE_ALWAYS, 0, NULL);
    if (count > 1 && strcmp(arguments[1], "nothing") == 0) return give("There is no distribution", 24), 1;
    give("RAsound1", 8);
    if (count > 1 && strcmp(arguments[1], "bad") == 0) {
        give("\x09\x00\x00\x00nonsense", 12);
    } else {
        uint8_t start[12] = {2, 0, 8, 0, 7, 0, 0, 0, 0x44, 0xac, 0, 0}, volume[8] = {5, 0, 4, 0, 0, 0x80, 0, 0x40};
        give(start, 12), give(volume, 8);
        static uint8_t sound[4 + 4096] = {3, 0, 0, 0x10};
        for (int i = 0; i < 21; i++) give(sound, sizeof sound);
    }
    ULONGLONG end = GetTickCount64() + 1500;
    while (GetTickCount64() < end) {
        uint8_t bytes[4096];
        DWORD n = 0, m, ready = 0;
        if (!PeekNamedPipe(in, NULL, 0, NULL, &ready, NULL)) break;
        if (ready == 0) { Sleep(10); continue; }
        if (!ReadFile(in, bytes, sizeof bytes, &n, NULL) || n == 0) break;
        WriteFile(file, bytes, n, &m, NULL);
    }
    return 0;
}
