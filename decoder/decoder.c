/* rattleamp-decoder: reads an MP3 from its input and writes plain sound to its output.
 *
 * It treats the file as hostile. Before it reads a byte, it closes every other open file and enters
 * seccomp strict mode, in which Linux only lets it read, write and exit. So a bad file can at worst
 * stop this process or make noise.
 *
 * "rattleamp-decoder sound" writes the sample rate, the channel count, the length of an MP3 frame in
 * samples and the `trim` (see is_facts), as 32-bit numbers, and then 16-bit samples until the end.
 *
 * "rattleamp-decoder index" decodes nothing. It writes the same four numbers.
 * Then, as 64-bit numbers, it writes where in the file each
 * STEP-th MP3 frame starts, and last how many samples long the whole song is (for one channel).
 *
 * "rattleamp-decoder tags" writes the song's title and artist, and "info" also its album and year
 * (see tags.c).
 *
 * "rattleamp-decoder skin" reads a Winamp skin instead of an MP3, and writes its pictures (see skin.c).
 *
 * All numbers are little-endian.
 *
 * Exit codes, which src/process.rt turns into messages: */
enum { FINISHED = 0, NOTHING_FOUND = 1, READ_OR_WRITE_FAILED = 2, NOT_LOCKED_DOWN = 3, NO_SUCH_JOB = 4 };

#define _GNU_SOURCE
#include <errno.h>
#include <linux/seccomp.h>
#include <stdint.h>
#include <string.h>
#include <sys/prctl.h>
#include <sys/syscall.h>
#include <unistd.h>

#define MINIMP3_IMPLEMENTATION
#include "../vendor/minimp3/minimp3.h"

#define INPUT_SIZE (64 * 1024)
/* How much of a file without any sound to read before giving up. Cover art comes before the sound,
 * and can be many megabytes. */
#define GIVE_UP_AFTER (64 * 1024 * 1024)
#define STEP 32

enum job { SOUND, INDEX, TAGS, INFO, SKIN, LOUDNESS, JOBS };

static uint8_t input[INPUT_SIZE];
static int16_t sound[MINIMP3_MAX_SAMPLES_PER_FRAME];
static mp3dec_t decoder;

/* The fuzz test replaces these three with its own. */
static void leave(int code);
static size_t read_some(uint8_t *to, size_t room);
static void write_all(const void *data, size_t size);

#include "tags.c"
#include "skin.c"

static void write_silence(uint64_t frames, int length, int channels) {
    static const int16_t silence[MINIMP3_MAX_SAMPLES_PER_FRAME];
    while (frames-- > 0) write_all(silence, (size_t)length * (size_t)channels * sizeof sound[0]);
}

/* Many encoders start a song with a frame that holds no sound, but facts about the song. It says "Xing"
 * or "Info" where the sound data would start. Returns whether this is one.
 *
 * MP3s are a little longer than what they were made from: encoders add silence before and after it.
 * LAME and FFmpeg write down how much, which goes in `trim`: a 1, then 12 bits of samples before it, and
 * 12 bits of samples after it. Without that, `trim` stays as it is. */
static int is_facts(const uint8_t *frame, size_t size, int channels, uint32_t *trim) {
    if (size < 4) return 0;
    int newest = frame[1] & 8; /* MPEG 1, and not 2 or 2.5. */
    size_t at = 4 + (size_t)(newest ? (channels == 1 ? 17 : 32) : (channels == 1 ? 9 : 17));
    if (size < at + 8 || (memcmp(frame + at, "Xing", 4) != 0 && memcmp(frame + at, "Info", 4) != 0)) return 0;
    int parts = frame[at + 7];
    at += 8 + (parts & 1 ? 4 : 0) + (parts & 2 ? 4 : 0) + (parts & 4 ? 100 : 0) + (parts & 8 ? 4 : 0);
    if (size >= at + 24 && (memcmp(frame + at, "LAME", 4) == 0 || memcmp(frame + at, "Lav", 3) == 0)) {
        *trim = 1u << 31 | (uint32_t)frame[at + 21] << 16 | (uint32_t)frame[at + 22] << 8 | frame[at + 23];
    }
    return 1;
}

/* The decoder only takes a frame that another one follows, or nothing at all. So the last one before a
 * tag at the end of the file has to be given to it alone. Returns how much of the input to give it. */
static size_t without_end_tag(size_t have) {
    if (have < HDR_SIZE || !hdr_valid(input)) return have;
    size_t size = (size_t)(hdr_frame_bytes(input, 0) + hdr_padding(input));
    if (size < HDR_SIZE || size + 8 > have) return have;
    int tag = memcmp(input + size, "TAG", 3) == 0 || memcmp(input + size, "APETAGEX", 8) == 0;
    return tag ? size : have;
}

#include "loudness.c"

/* Reads through the MP3, for its sound, its index or its loudness. */
static void read_song(enum job job) {
    size_t have = 0, silent = 0;
    /* `lost` counts frames before the first one that could be decoded. */
    uint64_t position = 0, frames = 0, lost = 0;
    int ended = 0, rate = 0, channels = 0, length = 0, facts = 0;
    int whole = 1;
    uint32_t trim = 0;

    mp3dec_init(&decoder);
    for (;;) {
        while (!ended && have < INPUT_SIZE) {
            size_t count = read_some(input + have, INPUT_SIZE - have);
            ended = count == 0;
            have += count;
        }
        if (have == 0) break;

        mp3dec_frame_info_t frame = {0};
        int samples = mp3dec_decode_frame(&decoder, input, (int)without_end_tag(have), job == INDEX ? NULL : sound, &frame);
        size_t used = (size_t)frame.frame_bytes;
        if (used == 0 || used > have) used = have; /* Nothing usable in what we have. */
        /* A frame can need sound data from the ones before it, which is missing after a jump or some
         * damage. It still takes up time, so it becomes silence, and the clock stays right. */
        int undecodable = samples == 0 && frame.hz != 0;
        if (undecodable) samples = (int)hdr_frame_samples(input + frame.frame_offset);

        if (rate == 0 && lost == 0 && !facts && samples > 0
            && is_facts(input + frame.frame_offset, used - (size_t)frame.frame_offset, frame.channels, &trim)) {
            facts = 1; /* Left out, as if it weren't there. */
        } else if (rate == 0 && undecodable) {
            lost++;
        } else if (samples > 0) {
            if (rate == 0) {
                rate = frame.hz;
                channels = frame.channels;
                length = samples;
                if (job == LOUDNESS) {
                    meter_start(rate);
                } else {
                    uint32_t header[4] = {(uint32_t)rate, (uint32_t)channels, (uint32_t)length, trim};
                    write_all(header, sizeof header);
                    /* More than this is not a jump, but junk that looked like frames. */
                    if (lost <= STEP) write_silence(lost, length, channels);
                }
            }
            /* A frame that suddenly has another format is damage, or a badly joined file. */
            if (frame.hz == rate && frame.channels == channels && samples == length) {
                if (job == INDEX && frames % STEP == 0) {
                    /* frame_offset is how much junk was skipped before the frame. */
                    uint64_t start = position + (uint64_t)frame.frame_offset;
                    write_all(&start, sizeof start);
                } else if (job == SOUND && undecodable) {
                    write_silence(1, length, channels);
                } else if (job == LOUDNESS && !undecodable) {
                    meter_take(sound, samples, channels);
                } else if (job == SOUND) {
                    write_all(sound, (size_t)samples * (size_t)channels * sizeof sound[0]);
                }
                frames++;
                if (job == LOUDNESS && frames * (uint64_t)length >= (uint64_t)rate * MEASURE_SECONDS) {
                    whole = 0;
                    break;
                }
            }
        }
        if (rate == 0) {
            silent += used;
            if (silent > GIVE_UP_AFTER) break;
        }

        position += used;
        have -= used;
        memmove(input, input + used, have);
    }
    if (rate == 0) leave(NOTHING_FOUND);
    if (job == INDEX) {
        uint64_t total = frames * (uint64_t)length;
        write_all(&total, sizeof total);
    }
    if (job == LOUDNESS) {
        int32_t message[3] = {meter_loudness(), (int32_t)meter.peak, whole};
        write_all(message, sizeof message);
    }
    leave(FINISHED);
}

static void do_job(enum job job) {
    if (job == TAGS) read_tags(2);
    else if (job == INFO) read_tags(FIELDS);
    else if (job == SKIN) read_skin();
    else read_song(job);
}

#ifndef FUZZ

/* Strict mode does not allow the exit call that libc makes, which ends all threads. */
static void leave(int code) {
    for (;;) syscall(SYS_exit, code);
}

static size_t read_some(uint8_t *to, size_t room) {
    for (;;) {
        ssize_t count = read(0, to, room);
        if (count >= 0) return (size_t)count;
        if (errno != EINTR) leave(READ_OR_WRITE_FAILED);
    }
}

static void write_all(const void *data, size_t size) {
    const uint8_t *next = data;
    while (size > 0) {
        ssize_t count = write(1, next, size);
        if (count < 0 && errno == EINTR) continue;
        if (count <= 0) leave(READ_OR_WRITE_FAILED);
        next += count;
        size -= (size_t)count;
    }
}

int main(int count, char **words) {
    static const char *const names[JOBS] = {[SOUND] = "sound", [INDEX] = "index", [TAGS] = "tags", [INFO] = "info", [SKIN] = "skin", [LOUDNESS] = "loudness"};
    int job = 0;
    while (job < JOBS && (count != 2 || strcmp(words[1], names[job]) != 0)) job++;
    if (job == JOBS) return NO_SUCH_JOB;
    if (close_range(2, ~0U, 0) != 0) return NOT_LOCKED_DOWN;
    if (prctl(PR_SET_SECCOMP, SECCOMP_MODE_STRICT) != 0) return NOT_LOCKED_DOWN;
    do_job((enum job)job);
}

#endif
