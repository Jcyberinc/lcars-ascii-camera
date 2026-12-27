//
//  UnixLibs.c
//  Unix C Playground
//
//  Extra Unix headers for the playground: fcntl.h (open + flags) and a
//  small dirent.h (directory listing). Registered as picoc include libraries.
//

#include "interpreter.h"

#include <fcntl.h>
#include <dirent.h>
#include <string.h>

void PlaygroundRegisterCameraLib(Picoc *pc);

#ifndef BUILTIN_MINI_STDLIB

/* ---------- fcntl.h ---------- */

static int O_RDONLYValue;
static int O_WRONLYValue;
static int O_RDWRValue;
static int O_CREATValue;
static int O_TRUNCValue;
static int O_APPENDValue;
static int O_EXCLValue;

static void PlaygroundFcntlOpen(struct ParseState *Parser, struct Value *ReturnValue, struct Value **Param, int NumArgs)
{
    /* mode is fixed at 0644: the playground has no umask to honour */
    ReturnValue->Val->Integer = open((char *)Param[0]->Val->Pointer, Param[1]->Val->Integer, 0644);
}

static struct LibraryFunction PlaygroundFcntlFunctions[] =
{
    { PlaygroundFcntlOpen, "int open(char *, int);" },
    { NULL,                NULL }
};

static void PlaygroundFcntlSetupFunc(Picoc *pc)
{
    O_RDONLYValue = O_RDONLY;
    O_WRONLYValue = O_WRONLY;
    O_RDWRValue = O_RDWR;
    O_CREATValue = O_CREAT;
    O_TRUNCValue = O_TRUNC;
    O_APPENDValue = O_APPEND;
    O_EXCLValue = O_EXCL;

    VariableDefinePlatformVar(pc, NULL, "O_RDONLY", &pc->IntType, (union AnyValue *)&O_RDONLYValue, FALSE);
    VariableDefinePlatformVar(pc, NULL, "O_WRONLY", &pc->IntType, (union AnyValue *)&O_WRONLYValue, FALSE);
    VariableDefinePlatformVar(pc, NULL, "O_RDWR", &pc->IntType, (union AnyValue *)&O_RDWRValue, FALSE);
    VariableDefinePlatformVar(pc, NULL, "O_CREAT", &pc->IntType, (union AnyValue *)&O_CREATValue, FALSE);
    VariableDefinePlatformVar(pc, NULL, "O_TRUNC", &pc->IntType, (union AnyValue *)&O_TRUNCValue, FALSE);
    VariableDefinePlatformVar(pc, NULL, "O_APPEND", &pc->IntType, (union AnyValue *)&O_APPENDValue, FALSE);
    VariableDefinePlatformVar(pc, NULL, "O_EXCL", &pc->IntType, (union AnyValue *)&O_EXCLValue, FALSE);
}

/* ---------- dirent.h ---------- */

static int PlaygroundZeroValue = 0;

static void PlaygroundDirentSetupFunc(Picoc *pc)
{
    if (!VariableDefined(pc, TableStrRegister(pc, "NULL")))
        VariableDefinePlatformVar(pc, NULL, "NULL", &pc->IntType, (union AnyValue *)&PlaygroundZeroValue, FALSE);
}

/* single-entry buffer returned by readdir(): programs read one entry at a
 * time, exactly like the classic static-buffer semantics of readdir(3) */
static char PlaygroundDirentBuffer[1024];

static void PlaygroundDirentOpendir(struct ParseState *Parser, struct Value *ReturnValue, struct Value **Param, int NumArgs)
{
    ReturnValue->Val->Pointer = opendir((char *)Param[0]->Val->Pointer);
}

static void PlaygroundDirentReaddir(struct ParseState *Parser, struct Value *ReturnValue, struct Value **Param, int NumArgs)
{
    struct dirent *Entry = readdir((DIR *)Param[0]->Val->Pointer);

    if (Entry == NULL)
        ReturnValue->Val->Pointer = NULL;
    else
    {
        memset(PlaygroundDirentBuffer, 0, sizeof(PlaygroundDirentBuffer));
        strncpy(PlaygroundDirentBuffer, Entry->d_name, sizeof(PlaygroundDirentBuffer) - 1);
        ReturnValue->Val->Pointer = PlaygroundDirentBuffer;
    }
}

static void PlaygroundDirentClosedir(struct ParseState *Parser, struct Value *ReturnValue, struct Value **Param, int NumArgs)
{
    ReturnValue->Val->Integer = closedir((DIR *)Param[0]->Val->Pointer);
}

static void PlaygroundDirentRewinddir(struct ParseState *Parser, struct Value *ReturnValue, struct Value **Param, int NumArgs)
{
    rewinddir((DIR *)Param[0]->Val->Pointer);
}

static struct LibraryFunction PlaygroundDirentFunctions[] =
{
    { PlaygroundDirentOpendir,   "DIR *opendir(char *);" },
    { PlaygroundDirentReaddir,   "struct dirent *readdir(DIR *);" },
    { PlaygroundDirentClosedir,  "int closedir(DIR *);" },
    { PlaygroundDirentRewinddir, "void rewinddir(DIR *);" },
    { NULL,                      NULL }
};

/* parsed when the header is included: the struct dirent programs see */
static const char PlaygroundDirentDefs[] =
    "typedef struct __DIRStruct DIR; "
    "struct dirent { char d_name[1024]; };";

/* ---------- registration ---------- */

void PlaygroundRegisterUnixLibs(Picoc *pc)
{
    /* the DIR handle type is opaque, sized like the real DIR */
    TypeCreateOpaqueStruct(pc, NULL, TableStrRegister(pc, "__DIRStruct"), sizeof(DIR));

    IncludeRegister(pc, "fcntl.h", &PlaygroundFcntlSetupFunc, &PlaygroundFcntlFunctions[0], NULL);
    IncludeRegister(pc, "dirent.h", &PlaygroundDirentSetupFunc, &PlaygroundDirentFunctions[0], PlaygroundDirentDefs);

    /* <camera.h> drives the LCARS camera effects on the live sensor feed. */
    PlaygroundRegisterCameraLib(pc);
}

#endif /* !BUILTIN_MINI_STDLIB */
