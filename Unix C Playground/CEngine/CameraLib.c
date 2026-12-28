//
//  CameraLib.c
//  Unix C Playground
//
//  Registers <camera.h> with the picoc interpreter. Programs call these
//  functions to drive the LCARS camera effects on the live sensor feed.
//

#include "picoc/interpreter.h"
#include "CameraHost.h"

static int FilterStandardValue = CameraFilterStandard;
static int FilterRedAlertValue = CameraFilterRedAlert;
static int FilterVulcanValue = CameraFilterVulcan;
static int FilterWarpValue = CameraFilterWarp;
static int FilterBorgValue = CameraFilterBorg;
static int FilterHologramValue = CameraFilterHologram;
static int FilterThermalValue = CameraFilterThermal;
static int FilterMirrorValue = CameraFilterMirror;
static int FilterSubspaceValue = CameraFilterSubspace;

static int RampStandardValue = AsciiRampStandard;
static int RampBlocksValue = AsciiRampBlocks;
static int RampBinaryValue = AsciiRampBinary;
static int RampTacticalValue = AsciiRampTactical;

static int ParticleOffValue = ParticleOff;
static int ParticleWarpValue = ParticleWarp;
static int ParticleDustValue = ParticleDust;
static int ParticleIonValue = ParticleIon;

/* ---------- intrinsics ---------- */

/* Define a FILTER_* constant only when it is not already defined. picoc keys
 * identifiers by string pointer, so a header can be included again under a
 * different pointer for the same name; a second setup pass must not redefine
 * the constants (that path has no parser state and would crash). */
static void DefineIntConstantIfUndefined(Picoc *pc, const char *name, int *storage)
{
    if (!VariableDefined(pc, TableStrRegister(pc, name)))
        VariableDefinePlatformVar(pc, NULL, (char *)name, &pc->IntType, (union AnyValue *)storage, FALSE);
}

static void CameraReset(struct ParseState *Parser, struct Value *ReturnValue, struct Value **Param, int NumArgs)
{
    PlaygroundCameraApplyFilter(CameraFilterStandard);
}

static void CameraFilter(struct ParseState *Parser, struct Value *ReturnValue, struct Value **Param, int NumArgs)
{
    PlaygroundCameraApplyFilter(Param[0]->Val->Integer);
}

static void CameraIntensity(struct ParseState *Parser, struct Value *ReturnValue, struct Value **Param, int NumArgs)
{
    PlaygroundCameraSetIntensity(Param[0]->Val->Integer);
}

static void CameraTint(struct ParseState *Parser, struct Value *ReturnValue, struct Value **Param, int NumArgs)
{
    PlaygroundCameraSetTint(Param[0]->Val->Integer, Param[1]->Val->Integer, Param[2]->Val->Integer);
}

static void CameraScanlines(struct ParseState *Parser, struct Value *ReturnValue, struct Value **Param, int NumArgs)
{
    PlaygroundCameraSetScanlines(Param[0]->Val->Integer);
}

static void CameraWarp(struct ParseState *Parser, struct Value *ReturnValue, struct Value **Param, int NumArgs)
{
    PlaygroundCameraSetWarp(Param[0]->Val->Integer);
}

static void CameraPosterize(struct ParseState *Parser, struct Value *ReturnValue, struct Value **Param, int NumArgs)
{
    PlaygroundCameraSetPosterize(Param[0]->Val->Integer);
}

static void CameraGlitch(struct ParseState *Parser, struct Value *ReturnValue, struct Value **Param, int NumArgs)
{
    PlaygroundCameraSetGlitch(Param[0]->Val->Integer);
}

static void CameraPulse(struct ParseState *Parser, struct Value *ReturnValue, struct Value **Param, int NumArgs)
{
    PlaygroundCameraSetPulse(Param[0]->Val->Integer);
}

static void CameraMirror(struct ParseState *Parser, struct Value *ReturnValue, struct Value **Param, int NumArgs)
{
    PlaygroundCameraSetMirror(Param[0]->Val->Integer);
}

static void CameraZoom(struct ParseState *Parser, struct Value *ReturnValue, struct Value **Param, int NumArgs)
{
    PlaygroundCameraSetZoom(Param[0]->Val->Integer);
}

static void CameraDelay(struct ParseState *Parser, struct Value *ReturnValue, struct Value **Param, int NumArgs)
{
    PlaygroundCameraDelay(Param[0]->Val->Integer);
}

static void CameraAscii(struct ParseState *Parser, struct Value *ReturnValue, struct Value **Param, int NumArgs)
{
    PlaygroundCameraSetAscii(Param[0]->Val->Integer);
}

static void CameraAsciiDensity(struct ParseState *Parser, struct Value *ReturnValue, struct Value **Param, int NumArgs)
{
    PlaygroundCameraSetAsciiDensity(Param[0]->Val->Integer);
}

static void CameraAsciiGrid(struct ParseState *Parser, struct Value *ReturnValue, struct Value **Param, int NumArgs)
{
    PlaygroundCameraSetAsciiGrid(Param[0]->Val->Integer, Param[1]->Val->Integer);
}

static void CameraAsciiRamp(struct ParseState *Parser, struct Value *ReturnValue, struct Value **Param, int NumArgs)
{
    PlaygroundCameraSetAsciiRamp(Param[0]->Val->Integer);
}

static void CameraParticles(struct ParseState *Parser, struct Value *ReturnValue, struct Value **Param, int NumArgs)
{
    PlaygroundCameraSetParticles(Param[0]->Val->Integer);
}

static struct LibraryFunction CameraFunctions[] =
{
    { CameraReset,     "void cam_reset();" },
    { CameraFilter,    "void cam_filter(int);" },
    { CameraIntensity, "void cam_intensity(int);" },
    { CameraTint,      "void cam_tint(int, int, int);" },
    { CameraScanlines, "void cam_scanlines(int);" },
    { CameraWarp,      "void cam_warp(int);" },
    { CameraPosterize, "void cam_posterize(int);" },
    { CameraGlitch,    "void cam_glitch(int);" },
    { CameraPulse,     "void cam_pulse(int);" },
    { CameraMirror,    "void cam_mirror(int);" },
    { CameraZoom,      "void cam_zoom(int);" },
    { CameraDelay,     "void cam_delay(int);" },
    { CameraAscii,     "void cam_ascii(int);" },
    { CameraAsciiDensity, "void cam_density(int);" },
    { CameraAsciiGrid, "void cam_grid(int, int);" },
    { CameraAsciiRamp, "void cam_ramp(int);" },
    { CameraParticles, "void cam_particles(int);" },
    { NULL,            NULL }
};

static void DefineIntConstant(Picoc *pc, const char *name, int *storage)
{
    /* Define only when not already defined. picoc keys identifiers by string
     * pointer, so a header can be included again under a different pointer
     * for the same name; a repeated setup pass must not redefine the
     * constants (that path has no parser state and would crash). */
    if (!VariableDefined(pc, TableStrRegister(pc, name)))
        VariableDefinePlatformVar(pc, NULL, (char *)name, &pc->IntType, (union AnyValue *)storage, FALSE);
}

static void CameraSetupFunc(Picoc *pc)
{
    DefineIntConstant(pc, "FILTER_STANDARD", &FilterStandardValue);
    DefineIntConstant(pc, "FILTER_RED_ALERT", &FilterRedAlertValue);
    DefineIntConstant(pc, "FILTER_VULCAN", &FilterVulcanValue);
    DefineIntConstant(pc, "FILTER_WARP", &FilterWarpValue);
    DefineIntConstant(pc, "FILTER_BORG", &FilterBorgValue);
    DefineIntConstant(pc, "FILTER_HOLOGRAM", &FilterHologramValue);
    DefineIntConstant(pc, "FILTER_THERMAL", &FilterThermalValue);
    DefineIntConstant(pc, "FILTER_MIRROR", &FilterMirrorValue);
    DefineIntConstant(pc, "FILTER_SUBSPACE", &FilterSubspaceValue);

    DefineIntConstant(pc, "RAMP_STANDARD", &RampStandardValue);
    DefineIntConstant(pc, "RAMP_BLOCKS", &RampBlocksValue);
    DefineIntConstant(pc, "RAMP_BINARY", &RampBinaryValue);
    DefineIntConstant(pc, "RAMP_TACTICAL", &RampTacticalValue);

    DefineIntConstant(pc, "PARTICLE_OFF", &ParticleOffValue);
    DefineIntConstant(pc, "PARTICLE_WARP", &ParticleWarpValue);
    DefineIntConstant(pc, "PARTICLE_DUST", &ParticleDustValue);
    DefineIntConstant(pc, "PARTICLE_ION", &ParticleIonValue);
}

void PlaygroundRegisterCameraLib(Picoc *pc)
{
    /* Register only. The setup runs when the program includes <camera.h>;
     * pre-including it here used to define the include marker under a
     * different string pointer than the lexer uses, which made every
     * program's include run the setup a second time and abort the program. */
    IncludeRegister(pc, "camera.h", &CameraSetupFunc, &CameraFunctions[0], NULL);
}
