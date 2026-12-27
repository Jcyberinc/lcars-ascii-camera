//
//  CameraHost.h
//  Unix C Playground
//
//  Shared camera-effect state written by a C program (in its forked child
//  process) and read by the live camera renderer in the app process.
//

#ifndef PLAYGROUND_CAMERA_HOST_H
#define PLAYGROUND_CAMERA_HOST_H

#ifdef __cplusplus
extern "C" {
#endif

typedef struct {
    int filter;      /* one of the FILTER_* ids below */
    int intensity;   /* 0...100 */
    int tintR;       /* 0...255 */
    int tintG;
    int tintB;
    int tintSet;     /* 1 when cam_tint() overrides the preset colour */
    int scanlines;   /* 0...100 */
    int warp;        /* 0...100 */
    int posterize;   /* 0 = off, 2...32 levels */
    int glitch;      /* 0...100 */
    int pulse;       /* 0 = steady, 1...120 pulse speed */
    int mirror;      /* 0 or 1 */
    int zoom;        /* 100...250 percent */
    int asciiOn;     /* 0 = raw filtered feed, 1 = ASCII composition */
    int asciiColumns;/* 20...140 glyph columns */
    int asciiRows;   /* 6...110 glyph rows */
    int asciiRamp;   /* one of the RAMP_* ids below */
    int particles;   /* one of the PARTICLE_* ids below */
} CameraEffectState;

enum {
    CameraFilterStandard = 0,
    CameraFilterRedAlert = 1,
    CameraFilterVulcan = 2,
    CameraFilterWarp = 3,
    CameraFilterBorg = 4,
    CameraFilterHologram = 5,
    CameraFilterThermal = 6,
    CameraFilterMirror = 7,
    CameraFilterSubspace = 8
};

enum {
    AsciiRampStandard = 0,
    AsciiRampBlocks = 1,
    AsciiRampBinary = 2,
    AsciiRampTactical = 3
};

enum {
    ParticleOff = 0,
    ParticleWarp = 1,
    ParticleDust = 2,
    ParticleIon = 3
};

/* Allocate/reset the shared state. Must run in the parent process before fork(). */
void PlaygroundCameraPrepareRun(void);

/* Copy the current shared state for the renderer. Safe to call at any time. */
void PlaygroundCameraReadState(CameraEffectState *out);

/* Mutators used by the C library exposed to playground programs. */
void PlaygroundCameraApplyFilter(int filter);
void PlaygroundCameraSetIntensity(int percent);
void PlaygroundCameraSetTint(int r, int g, int b);
void PlaygroundCameraSetScanlines(int amount);
void PlaygroundCameraSetWarp(int amount);
void PlaygroundCameraSetPosterize(int levels);
void PlaygroundCameraSetGlitch(int amount);
void PlaygroundCameraSetPulse(int speed);
void PlaygroundCameraSetMirror(int on);
void PlaygroundCameraSetZoom(int percent);
void PlaygroundCameraDelay(int milliseconds);
void PlaygroundCameraSetAscii(int on);
void PlaygroundCameraSetAsciiDensity(int columns);
void PlaygroundCameraSetAsciiGrid(int columns, int rows);
void PlaygroundCameraSetAsciiRamp(int id);
void PlaygroundCameraSetParticles(int mode);

#ifdef __cplusplus
}
#endif

#endif /* PLAYGROUND_CAMERA_HOST_H */
