//
//  CameraHost.c
//  Unix C Playground
//
//  The camera-effect state lives in a MAP_SHARED anonymous mapping created
//  before the interpreter forks. The child process updates it through the
//  cam_* C API, and the app process reads it every frame for the live feed.
//

#include "CameraHost.h"

#include <string.h>
#include <sys/mman.h>
#include <unistd.h>

static CameraEffectState gFallbackState;
static CameraEffectState *gSharedState = NULL;

static int ClampInt(int value, int low, int high)
{
    if (value < low) return low;
    if (value > high) return high;
    return value;
}

/* Glyph rows that fill a 4:3 frame for a given column count, given the
 * monospace cell aspect (cell height ~ 1.92x the glyph advance width). */
static int RowsForColumns(int columns)
{
    return ClampInt(columns * 39 / 100, 6, 110);
}

static void SetFilterDefaults(CameraEffectState *state, int filter)
{
    memset(state, 0, sizeof(*state));

    state->filter = ClampInt(filter, CameraFilterStandard, CameraFilterSubspace);
    state->intensity = 100;
    state->tintR = 255;
    state->tintG = 255;
    state->tintB = 255;
    state->tintSet = 0;
    state->scanlines = 0;
    state->warp = 0;
    state->posterize = 0;
    state->glitch = 0;
    state->pulse = 0;
    state->mirror = 0;
    state->zoom = 100;
    state->asciiOn = 1;
    state->asciiColumns = 96;
    state->asciiRows = RowsForColumns(96);
    state->asciiRamp = AsciiRampStandard;
    state->particles = ParticleOff;

    switch (state->filter)
    {
        case CameraFilterRedAlert:
            state->scanlines = 45;
            state->glitch = 12;
            state->pulse = 55;
            break;

        case CameraFilterVulcan:
            state->intensity = 90;
            state->scanlines = 55;
            break;

        case CameraFilterWarp:
            state->scanlines = 22;
            state->warp = 85;
            state->glitch = 25;
            state->zoom = 140;
            break;

        case CameraFilterBorg:
            state->intensity = 95;
            state->scanlines = 32;
            state->posterize = 5;
            state->glitch = 65;
            state->pulse = 28;
            break;

        case CameraFilterHologram:
            state->intensity = 88;
            state->scanlines = 68;
            state->glitch = 30;
            state->pulse = 18;
            state->zoom = 108;
            break;

        case CameraFilterThermal:
            state->intensity = 100;
            break;

        case CameraFilterMirror:
            state->intensity = 92;
            state->scanlines = 16;
            state->glitch = 20;
            state->mirror = 1;
            break;

        case CameraFilterSubspace:
            state->scanlines = 28;
            state->warp = 48;
            state->glitch = 88;
            state->pulse = 60;
            state->zoom = 115;
            break;

        default:
            break;
    }
}

static CameraEffectState *EnsureSharedState(void)
{
    if (gSharedState != NULL)
        return gSharedState;

    /* MAP_ANON keeps the mapping alive across fork() and shared between the
     * parent app and the interpreter child. */
    void *memory = mmap(NULL,
                        sizeof(CameraEffectState),
                        PROT_READ | PROT_WRITE,
                        MAP_SHARED | MAP_ANON,
                        -1,
                        0);

    if (memory == MAP_FAILED)
    {
        /* No shared mapping available (rare); fall back to process-local state
         * so the C API still works inside the interpreter. */
        gSharedState = &gFallbackState;
        memset(gSharedState, 0, sizeof(*gSharedState));
    }
    else
    {
        gSharedState = (CameraEffectState *)memory;
    }

    return gSharedState;
}

void PlaygroundCameraPrepareRun(void)
{
    CameraEffectState *state = EnsureSharedState();
    CameraEffectState defaults;

    SetFilterDefaults(&defaults, CameraFilterStandard);
    memcpy(state, &defaults, sizeof(defaults));
    __sync_synchronize();
}

void PlaygroundCameraReadState(CameraEffectState *out)
{
    if (out == NULL)
        return;

    if (gSharedState == NULL)
    {
        /* No run has started yet: report the standard look. */
        SetFilterDefaults(out, CameraFilterStandard);
        return;
    }

    memcpy(out, gSharedState, sizeof(*out));
}

void PlaygroundCameraApplyFilter(int filter)
{
    CameraEffectState *state = EnsureSharedState();
    CameraEffectState preset;
    CameraEffectState asciiPrefs;

    /* ASCII styling survives filter changes: cam_filter() replaces the look,
     * not the composition settings a program already chose. */
    asciiPrefs.asciiOn = state->asciiOn;
    asciiPrefs.asciiColumns = state->asciiColumns;
    asciiPrefs.asciiRows = state->asciiRows;
    asciiPrefs.asciiRamp = state->asciiRamp;
    asciiPrefs.particles = state->particles;

    SetFilterDefaults(&preset, filter);
    memcpy(state, &preset, sizeof(preset));

    state->asciiOn = asciiPrefs.asciiOn;
    state->asciiColumns = asciiPrefs.asciiColumns;
    state->asciiRows = asciiPrefs.asciiRows;
    state->asciiRamp = asciiPrefs.asciiRamp;
    state->particles = asciiPrefs.particles;
    __sync_synchronize();
}

void PlaygroundCameraSetIntensity(int percent)
{
    EnsureSharedState()->intensity = ClampInt(percent, 0, 100);
}

void PlaygroundCameraSetTint(int r, int g, int b)
{
    CameraEffectState *state = EnsureSharedState();

    state->tintR = ClampInt(r, 0, 255);
    state->tintG = ClampInt(g, 0, 255);
    state->tintB = ClampInt(b, 0, 255);
    state->tintSet = 1;
}

void PlaygroundCameraSetScanlines(int amount)
{
    EnsureSharedState()->scanlines = ClampInt(amount, 0, 100);
}

void PlaygroundCameraSetWarp(int amount)
{
    EnsureSharedState()->warp = ClampInt(amount, 0, 100);
}

void PlaygroundCameraSetPosterize(int levels)
{
    CameraEffectState *state = EnsureSharedState();

    if (levels <= 1)
        state->posterize = 0;
    else
        state->posterize = ClampInt(levels, 2, 32);
}

void PlaygroundCameraSetGlitch(int amount)
{
    EnsureSharedState()->glitch = ClampInt(amount, 0, 100);
}

void PlaygroundCameraSetPulse(int speed)
{
    EnsureSharedState()->pulse = ClampInt(speed, 0, 120);
}

void PlaygroundCameraSetMirror(int on)
{
    EnsureSharedState()->mirror = (on != 0) ? 1 : 0;
}

void PlaygroundCameraSetZoom(int percent)
{
    EnsureSharedState()->zoom = ClampInt(percent, 100, 250);
}

void PlaygroundCameraDelay(int milliseconds)
{
    if (milliseconds <= 0)
        return;

    if (milliseconds > 5000)
        milliseconds = 5000;

    usleep((useconds_t)milliseconds * 1000u);
}

void PlaygroundCameraSetAscii(int on)
{
    EnsureSharedState()->asciiOn = (on != 0) ? 1 : 0;
}

void PlaygroundCameraSetAsciiDensity(int columns)
{
    CameraEffectState *state = EnsureSharedState();

    columns = ClampInt(columns, 20, 140);
    state->asciiColumns = columns;
    state->asciiRows = RowsForColumns(columns);
}

void PlaygroundCameraSetAsciiGrid(int columns, int rows)
{
    CameraEffectState *state = EnsureSharedState();

    state->asciiColumns = ClampInt(columns, 20, 140);
    state->asciiRows = ClampInt(rows, 6, 110);
}

void PlaygroundCameraSetAsciiRamp(int id)
{
    EnsureSharedState()->asciiRamp = ClampInt(id, AsciiRampStandard, AsciiRampTactical);
}

void PlaygroundCameraSetParticles(int mode)
{
    EnsureSharedState()->particles = ClampInt(mode, ParticleOff, ParticleIon);
}
