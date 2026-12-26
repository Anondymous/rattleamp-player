/* How loud a song is, by ITU-R BS.1770-4: the sound goes through two filters that weigh it as ears do,
 * its power is taken over blocks of 0.4 seconds that start every 0.1 seconds, and the mean is taken
 * over the blocks that are not too quiet. Part of decoder.c. Nothing here allocates.
 * Don't build this with -ffast-math: the checks for numbers that are not numbers would go. */
#include <math.h>

#define TINY 1e-30          /* Far below anything to be heard. */
#define BINS 750            /* Tenths of a LUFS, from -70 to +5. */
#define MEASURE_SECONDS 600 /* A longer song is judged by this much of its start. */

static struct {
    double b[2][3], a[2][2]; /* The two filters. */
    double z[2][2][2];       /* [channel][filter] what each remembers. */
    double part[4];          /* The power of the last four tenths of a second. */
    double sum;              /* Of the tenth that is filling. */
    uint32_t in_part, tenth, parts;
    uint32_t count[BINS];
    double power[BINS];
    uint32_t peak;
    uint64_t frames;
} meter;

static void meter_start(int rate) {
    memset(&meter, 0, sizeof meter);
    const double pi = 3.14159265358979323846;
    /* The shelf and the high-pass of BS.1770, worked out for any rate (the standard gives 48000 only). */
    double k = tan(pi * 1681.974450955533 / rate), q = 0.7071752369554196;
    double vh = pow(10.0, 3.999843853973347 / 20.0), vb = pow(vh, 0.4996667741545416);
    double a0 = 1.0 + k / q + k * k;
    meter.b[0][0] = (vh + vb * k / q + k * k) / a0;
    meter.b[0][1] = 2.0 * (k * k - vh) / a0;
    meter.b[0][2] = (vh - vb * k / q + k * k) / a0;
    meter.a[0][0] = 2.0 * (k * k - 1.0) / a0;
    meter.a[0][1] = (1.0 - k / q + k * k) / a0;
    k = tan(pi * 38.13547087602444 / rate); q = 0.5003270373238773;
    a0 = 1.0 + k / q + k * k;
    meter.b[1][0] = 1.0; meter.b[1][1] = -2.0; meter.b[1][2] = 1.0;
    meter.a[1][0] = 2.0 * (k * k - 1.0) / a0;
    meter.a[1][1] = (1.0 - k / q + k * k) / a0;
    meter.tenth = (uint32_t)rate / 10;
}

static void meter_block(void) {
    meter.part[meter.parts % 4] = meter.sum / meter.tenth;
    meter.sum = 0;
    meter.in_part = 0;
    if (++meter.parts < 4) return;
    double power = (meter.part[0] + meter.part[1] + meter.part[2] + meter.part[3]) / 4;
    if (!(power > 0)) return;
    double tenths = (-0.691 + 10.0 * log10(power) + 70.0) * 10.0;
    if (!(tenths >= 0)) return; /* Quieter than -70: never counts. */
    int bin = tenths >= BINS ? BINS - 1 : (int)tenths;
    meter.count[bin]++;
    meter.power[bin] += power;
}

static void meter_take(const int16_t *samples, int frames, int channels) {
    for (int i = 0; i < frames; i++) {
        for (int c = 0; c < channels; c++) {
            int s = samples[i * channels + c];
            uint32_t size = (uint32_t)(s < 0 ? -s : s);
            if (size > meter.peak) meter.peak = size;
            double x = s / 32768.0;
            for (int f = 0; f < 2; f++) {
                double *z = meter.z[c][f];
                double y = meter.b[f][0] * x + z[0];
                z[0] = meter.b[f][1] * x - meter.a[f][0] * y + z[1];
                z[1] = meter.b[f][2] * x - meter.a[f][1] * y;
                /* Numbers this small are silence, and far slower to work with than zero. */
                if (z[0] < TINY && z[0] > -TINY) z[0] = 0;
                if (z[1] < TINY && z[1] > -TINY) z[1] = 0;
                x = y;
            }
            /* One channel comes out of both speakers. */
            meter.sum += channels == 1 ? 2 * x * x : x * x;
        }
        if (++meter.in_part == meter.tenth) meter_block();
    }
    meter.frames += (uint64_t)frames;
}

/* Hundredths of a LUFS, the unit of BS.1770, in which 0 is the loudest. -7000 if nothing in it is loud enough to count. */
static int32_t meter_loudness(void) {
    double sum = 0; uint64_t count = 0;
    for (int i = 0; i < BINS; i++) { sum += meter.power[i]; count += meter.count[i]; }
    if (count == 0) return -7000;
    /* Only blocks that are no more than 10 below the mean of those count. */
    double gate = (-0.691 + 10.0 * log10(sum / count) - 10.0 + 70.0) * 10.0;
    sum = 0; count = 0;
    for (int i = gate < 0 ? 0 : (int)gate; i < BINS; i++) { sum += meter.power[i]; count += meter.count[i]; }
    if (count == 0) return -7000;
    double loudness = -0.691 + 10.0 * log10(sum / count);
    return (int32_t)floor(loudness * 100.0 + 0.5);
}
