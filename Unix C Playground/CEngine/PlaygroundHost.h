//
//  PlaygroundHost.h
//  Unix C Playground
//
//  Runs user C programs under the picoc interpreter, each in a forked child
//  process with its stdout/stderr streamed back through a callback.
//

#ifndef PLAYGROUND_HOST_H
#define PLAYGROUND_HOST_H

#include <stdio.h>

#ifdef __cplusplus
extern "C" {
#endif

/* Called from the engine thread with chunks of program output (NUL-terminated UTF-8). */
typedef void (*PlaygroundOutputFn)(const char *chunk, void *context);

/*
 * Run a program.
 *
 *   vfsDir          - directory the program starts in (its "home" on the virtual disk)
 *   source          - the C source text to compile and run
 *   stdinText       - text fed to the program's stdin (empty string = immediate EOF)
 *   timeoutSeconds  - kill the program after this long (<= 0 means the default)
 *   onOutput        - called with output chunks as they are produced, may be NULL
 *   context         - passed through to onOutput
 *   outExitValue    - receives the program's exit code
 *   outTimedOut     - receives 1 if the program was killed by the timeout
 *   errText         - buffer for a setup error message (empty when all went well)
 *
 * Returns 0 on success, -1 if the program could not be started (errText says why).
 */
int PlaygroundRunProgram(const char *vfsDir,
                         const char *source,
                         const char *stdinText,
                         int timeoutSeconds,
                         PlaygroundOutputFn onOutput,
                         void *context,
                         int *outExitValue,
                         int *outTimedOut,
                         char *errText,
                         int errTextLen);

/* Force-stops the currently running program (if any). */
void PlaygroundStopProgram(void);

#ifdef __cplusplus
}
#endif

#endif /* PLAYGROUND_HOST_H */
