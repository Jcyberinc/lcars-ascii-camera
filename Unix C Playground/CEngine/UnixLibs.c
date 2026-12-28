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
#include <sys/stat.h>
#include <string.h>

void PlaygroundRegisterCameraLib(Picoc *pc);

#ifndef BUILTIN_MINI_STDLIB

/* ---------- sys/stat.h ---------- */

/* Keep this layout in sync with PlaygroundStatDefs below. */
struct PlaygroundStat
{
    long st_size;
    unsigned int st_mode;
};

static void PlaygroundCopyStat(const struct stat *Native, struct PlaygroundStat *Result)
{
    Result->st_size = (long)Native->st_size;
    Result->st_mode = (unsigned int)Native->st_mode;
}

static void PlaygroundStatPath(struct ParseState *Parser, struct Value *ReturnValue, struct Value **Param, int NumArgs)
{
    struct stat Native;
    int Result = stat((char *)Param[0]->Val->Pointer, &Native);

    if (Result == 0)
        PlaygroundCopyStat(&Native, (struct PlaygroundStat *)Param[1]->Val->Pointer);

    ReturnValue->Val->Integer = Result;
}

static void PlaygroundFstatDescriptor(struct ParseState *Parser, struct Value *ReturnValue, struct Value **Param, int NumArgs)
{
    struct stat Native;
    int Result = fstat(Param[0]->Val->Integer, &Native);

    if (Result == 0)
        PlaygroundCopyStat(&Native, (struct PlaygroundStat *)Param[1]->Val->Pointer);

    ReturnValue->Val->Integer = Result;
}

static int PlaygroundSIFMTValue;
static int PlaygroundSIFREGValue;
static int PlaygroundSIFDIRValue;

static void PlaygroundStatSetupFunc(Picoc *pc)
{
    PlaygroundSIFMTValue = S_IFMT;
    PlaygroundSIFREGValue = S_IFREG;
    PlaygroundSIFDIRValue = S_IFDIR;

    VariableDefinePlatformVar(pc, NULL, "S_IFMT", &pc->IntType, (union AnyValue *)&PlaygroundSIFMTValue, FALSE);
    VariableDefinePlatformVar(pc, NULL, "S_IFREG", &pc->IntType, (union AnyValue *)&PlaygroundSIFREGValue, FALSE);
    VariableDefinePlatformVar(pc, NULL, "S_IFDIR", &pc->IntType, (union AnyValue *)&PlaygroundSIFDIRValue, FALSE);
}

static struct LibraryFunction PlaygroundStatFunctions[] =
{
    { PlaygroundStatPath,       "int stat(char *, struct stat *);" },
    { PlaygroundFstatDescriptor,"int fstat(int, struct stat *);" },
    { NULL,                     NULL }
};

static const char PlaygroundStatDefs[] =
    "struct stat { long st_size; unsigned int st_mode; };";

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
static int PlaygroundDTUnknownValue;
static int PlaygroundDTFifoValue;
static int PlaygroundDTCHRValue;
static int PlaygroundDTDirValue;
static int PlaygroundDTBLKValue;
static int PlaygroundDTRegValue;
static int PlaygroundDTLNKValue;
static int PlaygroundDTSockValue;

static void PlaygroundDirentSetupFunc(Picoc *pc)
{
    if (!VariableDefined(pc, TableStrRegister(pc, "NULL")))
        VariableDefinePlatformVar(pc, NULL, "NULL", &pc->IntType, (union AnyValue *)&PlaygroundZeroValue, FALSE);

    PlaygroundDTUnknownValue = DT_UNKNOWN;
    PlaygroundDTFifoValue = DT_FIFO;
    PlaygroundDTCHRValue = DT_CHR;
    PlaygroundDTDirValue = DT_DIR;
    PlaygroundDTBLKValue = DT_BLK;
    PlaygroundDTRegValue = DT_REG;
    PlaygroundDTLNKValue = DT_LNK;
    PlaygroundDTSockValue = DT_SOCK;

    VariableDefinePlatformVar(pc, NULL, "DT_UNKNOWN", &pc->IntType, (union AnyValue *)&PlaygroundDTUnknownValue, FALSE);
    VariableDefinePlatformVar(pc, NULL, "DT_FIFO", &pc->IntType, (union AnyValue *)&PlaygroundDTFifoValue, FALSE);
    VariableDefinePlatformVar(pc, NULL, "DT_CHR", &pc->IntType, (union AnyValue *)&PlaygroundDTCHRValue, FALSE);
    VariableDefinePlatformVar(pc, NULL, "DT_DIR", &pc->IntType, (union AnyValue *)&PlaygroundDTDirValue, FALSE);
    VariableDefinePlatformVar(pc, NULL, "DT_BLK", &pc->IntType, (union AnyValue *)&PlaygroundDTBLKValue, FALSE);
    VariableDefinePlatformVar(pc, NULL, "DT_REG", &pc->IntType, (union AnyValue *)&PlaygroundDTRegValue, FALSE);
    VariableDefinePlatformVar(pc, NULL, "DT_LNK", &pc->IntType, (union AnyValue *)&PlaygroundDTLNKValue, FALSE);
    VariableDefinePlatformVar(pc, NULL, "DT_SOCK", &pc->IntType, (union AnyValue *)&PlaygroundDTSockValue, FALSE);
}

/* single-entry buffer returned by readdir(): programs read one entry at a
 * time, exactly like the classic static-buffer semantics of readdir(3) */
struct PlaygroundDirent
{
    char d_name[1024];
    unsigned char d_type;
};

static struct PlaygroundDirent PlaygroundDirentBuffer;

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
        memset(&PlaygroundDirentBuffer, 0, sizeof(PlaygroundDirentBuffer));
        strncpy(PlaygroundDirentBuffer.d_name, Entry->d_name, sizeof(PlaygroundDirentBuffer.d_name) - 1);
        PlaygroundDirentBuffer.d_type = Entry->d_type;
        ReturnValue->Val->Pointer = &PlaygroundDirentBuffer;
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
    "struct dirent { char d_name[1024]; unsigned char d_type; };";

/* ---------- registration ---------- */

void PlaygroundRegisterUnixLibs(Picoc *pc)
{
    /* the DIR handle type is opaque, sized like the real DIR */
    TypeCreateOpaqueStruct(pc, NULL, TableStrRegister(pc, "__DIRStruct"), sizeof(DIR));

    IncludeRegister(pc, "sys/stat.h", &PlaygroundStatSetupFunc, &PlaygroundStatFunctions[0], PlaygroundStatDefs);
    IncludeRegister(pc, "fcntl.h", &PlaygroundFcntlSetupFunc, &PlaygroundFcntlFunctions[0], NULL);
    IncludeRegister(pc, "dirent.h", &PlaygroundDirentSetupFunc, &PlaygroundDirentFunctions[0], PlaygroundDirentDefs);

    /* <camera.h> drives the LCARS camera effects on the live sensor feed. */
    PlaygroundRegisterCameraLib(pc);
}

#endif /* !BUILTIN_MINI_STDLIB */
