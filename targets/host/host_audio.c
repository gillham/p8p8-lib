/* The voices of the host library's host_audio module: sixteen oscillators mixed into one
 * stream of samples, on the thread SDL2 calls for sound, so that the sound goes on while
 * the program is busy.  The program sets a voice's wave, pitch and volume (host_audio.p8);
 * this file turns that into samples.  It is compiled with the program (%link in the
 * module names it).
 *
 * SDL2's own header is not used: what is needed of it is declared here, so the program is
 * built without the header's directory being named.  The layout of SDL_AudioSpec is that
 * of SDL 2.0 and has not changed.
 */

#include <stdint.h>
#include <string.h>

#define VOICES 16
#define RATE 44100

enum { PULSE = 0, SAW = 1, TRIANGLE = 2, NOISE = 3 };

/* What the program sets (plain words: the mixer reads them as they are). */
static struct setting {
    volatile uint32_t wave;
    volatile uint32_t hz16;         /* the pitch in 16ths of a hertz */
    volatile uint32_t volume;       /* 0 to 15; 0 lets the voice go */
    volatile uint32_t duty;         /* a pulse's width, 0 to 255 */
    volatile uint32_t release;      /* frames (60ths of a second) a voice takes to fade when let go */
} settings[VOICES];

/* What the mixer keeps. */
static struct state {
    uint32_t phase;                 /* the place in the wave, all 32 bits one cycle */
    uint32_t noise;                 /* a shift register */
    int32_t sample;                 /* the noise's level now */
    float level;                    /* the loudness now, 0 to 1: it follows the volume without a jump */
} states[VOICES];

static volatile uint32_t master = 15;
static int started;

/* The program's pulse: two words the program keeps (host.p8).  The first changes whenever
 * the program comes by (a frame, a wait, a key read), the second is set while it knows it
 * will be away (the window is changing to the whole screen).  A program that has stopped
 * coming by leaves its voices as they were, a note that goes on and on; so the sound is
 * faded out when the first word has not changed for stall_limit samples, or the second is
 * set, and comes back when the program does. */
static volatile uint32_t *pulse;
static volatile uint32_t stall_limit = RATE / 10;
static uint32_t pulse_seen;
static uint32_t pulse_age;
static float live = 1.0f;

/* samples the whole sound takes to fade out and in around a stall: 10 ms */
#define FADE (RATE / 100.0f)

/* samples a voice needs to come up, and to change between two volumes: 2 ms */
#define QUICK (RATE / 500.0f)

static void mix(int16_t *out, int count)
{
    int n, v;
    float sum[512];
    while (count > 0) {
        int part = count > 512 ? 512 : count;
        for (n = 0; n < part; n++)
            sum[n] = 0.0f;
        for (v = 0; v < VOICES; v++) {
            struct setting *s = &settings[v];
            struct state *t = &states[v];
            float target = (float)(s->volume & 15) / 15.0f;
            uint32_t release = s->release ? s->release : 1;
            float up = 1.0f / QUICK;
            float down = target > 0.0f ? up : 1.0f / ((float)release * RATE / 60.0f);
            /* (16ths of a hertz into steps of the phase: 2^32 / (16 * RATE) each) */
            uint32_t step = (uint32_t)((double)s->hz16 * (4294967296.0 / (16.0 * RATE)));
            uint32_t wave = s->wave;
            uint32_t duty = (s->duty & 255) << 24;
            if (duty == 0)
                duty = 0x80000000u;
            if (target == 0.0f && t->level == 0.0f)
                continue;
            if (t->noise == 0)
                t->noise = 0x7ffff8u + v;
            for (n = 0; n < part; n++) {
                float value;
                uint32_t before = t->phase;
                t->phase += step;
                switch (wave) {
                case SAW:
                    value = (float)(int32_t)t->phase / 2147483648.0f;
                    break;
                case TRIANGLE: {
                    uint32_t p = t->phase;
                    if (p & 0x80000000u)
                        p = ~p;
                    value = (float)p / 1073741824.0f - 1.0f;
                    break;
                }
                case NOISE:
                    /* a new level each time the phase goes round: the pitch is how often */
                    if (t->phase < before) {
                        uint32_t bit = ((t->noise >> 22) ^ (t->noise >> 17)) & 1;
                        t->noise = ((t->noise << 1) | bit) & 0x7fffffu;
                        t->sample = (int32_t)(t->noise & 0xff) - 128;
                    }
                    value = (float)t->sample / 128.0f;
                    break;
                default:
                    value = t->phase < duty ? 1.0f : -1.0f;
                    break;
                }
                if (t->level < target) {
                    t->level += up;
                    if (t->level > target)
                        t->level = target;
                } else if (t->level > target) {
                    t->level -= down;
                    if (t->level < target)
                        t->level = target;
                }
                sum[n] += value * t->level;
            }
        }
        {
            /* a voice at full volume is a fifth of the range: five can be loud together */
            float gain = 6500.0f * (float)(master & 15) / 15.0f;
            float wanted = 1.0f;
            if (pulse && stall_limit) {
                uint32_t now = pulse[0];
                if (now != pulse_seen) {
                    pulse_seen = now;
                    pulse_age = 0;
                } else if (pulse_age < 0x40000000u)
                    pulse_age += (uint32_t)part;
                if (pulse_age > stall_limit || pulse[1] != 0)
                    wanted = 0.0f;
            }
            for (n = 0; n < part; n++) {
                float value;
                if (live < wanted) {
                    live += 1.0f / FADE;
                    if (live > wanted)
                        live = wanted;
                } else if (live > wanted) {
                    live -= 1.0f / FADE;
                    if (live < wanted)
                        live = wanted;
                }
                value = sum[n] * gain * live;
                if (value > 32767.0f)
                    value = 32767.0f;
                if (value < -32768.0f)
                    value = -32768.0f;
                out[n] = (int16_t)value;
            }
        }
        out += part;
        count -= part;
    }
}

/* ---- SDL2 ---- */

typedef struct {
    int freq;
    uint16_t format;
    uint8_t channels;
    uint8_t silence;
    uint16_t samples;
    uint16_t padding;
    uint32_t size;
    void (*callback)(void *userdata, uint8_t *stream, int len);
    void *userdata;
} spec;

extern int SDL_InitSubSystem(uint32_t flags);
extern uint32_t SDL_OpenAudioDevice(const char *device, int iscapture, const spec *desired, spec *obtained, int allowed_changes);
extern void SDL_PauseAudioDevice(uint32_t device, int pause_on);

static void fill(void *userdata, uint8_t *stream, int len)
{
    (void)userdata;
    mix((int16_t *)stream, len / 2);
}

/* The sound is opened: 0 when it is, -1 when the machine gives none (the voices can be set all the same). */
int p8host_audio_init(void)
{
    spec want, have;
    uint32_t device;
    if (started)
        return 0;
    if (SDL_InitSubSystem(0x10) != 0)
        return -1;
    memset(&want, 0, sizeof want);
    want.freq = RATE;
    want.format = 0x8010;       /* signed 16 bits, the low byte first */
    want.channels = 1;
    want.samples = 512;
    want.callback = fill;
    device = SDL_OpenAudioDevice(0, 0, &want, &have, 0);
    if (device == 0)
        return -1;
    SDL_PauseAudioDevice(device, 0);
    started = 1;
    return 0;
}

void p8host_audio_voice(int voice, int wave, int hz16, int volume)
{
    if (voice < 0 || voice >= VOICES)
        return;
    /* (a voice that is let go fades as what it was: its wave and pitch stay) */
    if ((volume & 15) != 0) {
        settings[voice].wave = (uint32_t)wave;
        settings[voice].hz16 = (uint32_t)hz16;
    }
    settings[voice].volume = (uint32_t)volume;
}

void p8host_audio_width(int voice, int duty)
{
    if (voice >= 0 && voice < VOICES)
        settings[voice].duty = (uint32_t)duty;
}

void p8host_audio_release(int voice, int frames)
{
    if (voice >= 0 && voice < VOICES)
        settings[voice].release = (uint32_t)frames;
}

void p8host_audio_master(int volume)
{
    master = (uint32_t)volume;
}

/* The program's pulse (see above), and after how many frames without it the sound fades:
 * 0 for never. */
void p8host_audio_pulse(uint32_t *words, int frames)
{
    stall_limit = (uint32_t)frames * (RATE / 60);
    pulse = words;
}

/* Samples made here and now instead of by SDL's thread: for a program that has not opened
 * the sound (a test, or one that writes the samples to a file). */
void p8host_audio_render(int16_t *out, int count)
{
    if (!started)
        mix(out, count);
}
