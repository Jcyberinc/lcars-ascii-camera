//
//  PlaygroundHost.c
//  Unix C Playground
//
//  Runs a C program with the picoc interpreter in a forked child process,
//  capturing its output through a pipe and enforcing a run timeout.
//

#include "PlaygroundHost.h"

#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <fcntl.h>
#include <errno.h>
#include <signal.h>
#include <poll.h>
#include <time.h>
#include <sys/wait.h>
#include <sys/types.h>

#include "picoc.h"
#include "CameraHost.h"

#include <TargetConditionals.h>

extern void PlaygroundRegisterUnixLibs(Picoc *pc);
extern void PlaygroundRegisterCameraLib(Picoc *pc);

#define PLAYGROUND_STACK_SIZE (256 * 1024)
#define PLAYGROUND_DEFAULT_TIMEOUT 10

static volatile pid_t gChildPid = 0;

#define HOST_SET_ERR(...) \
    do { if (errText != NULL && errTextLen > 0) snprintf(errText, (size_t)errTextLen, __VA_ARGS__); } while (0)

/* interpret and run the program; returns its exit value */
static int RunPicocChild(const char *source)
{
    Picoc pc;
    char *Argv[1];
    int ExitValue;

    Argv[0] = (char *)"main";

    PicocInitialise(&pc, PLAYGROUND_STACK_SIZE);
    PlaygroundRegisterUnixLibs(&pc);
    PlaygroundRegisterCameraLib(&pc);

    if (PicocPlatformSetExitPoint(&pc))
    {
        /* the program exited (or failed) via longjmp; the error text was
         * already written to our captured stdout */
        ExitValue = pc.PicocExitValue;
    }
    else
    {
        PicocParse(&pc, "main.c", source, (int)strlen(source), TRUE, FALSE, TRUE, TRUE);
        PicocCallMain(&pc, 1, Argv);
        ExitValue = pc.PicocExitValue;
        /* no PicocCleanup(): its teardown aborts on the Darwin allocator,
         * and the child process exits immediately anyway */
    }

    return ExitValue;
}

static void WriteStdinFile(const char *stdinText, char *InPath, size_t InPathSize)
{
    const char *Tmp = getenv("TMPDIR");

    if (Tmp == NULL || *Tmp == '\0')
        Tmp = "/tmp";

    snprintf(InPath, InPathSize, "%s/playground_stdin_%d", Tmp, (int)getpid());

    FILE *InFile = fopen(InPath, "w");

    if (InFile != NULL)
    {
        fwrite(stdinText, 1, strlen(stdinText), InFile);
        fclose(InFile);
    }
}

/* run in the current process - the path on iOS devices (whose sandbox kills
 * apps that spawn child processes) and the fallback when fork() is unavailable */
static int RunInProcess(const char *vfsDir, const char *source, const char *InPath,
                        PlaygroundOutputFn onOutput, void *context,
                        int *outExitValue, char *errText, int errTextLen)
{
    char OutPath[512];
    const char *Tmp = getenv("TMPDIR");

    if (Tmp == NULL || *Tmp == '\0')
        Tmp = "/tmp";

    snprintf(OutPath, sizeof(OutPath), "%s/playground_out_%d", Tmp, (int)getpid());

    int OutFd = open(OutPath, O_WRONLY | O_CREAT | O_TRUNC, 0600);

    if (OutFd < 0)
    {
        HOST_SET_ERR("could not create output file: %s", strerror(errno));
        return -1;
    }

    int SavedOut = dup(STDOUT_FILENO);
    int SavedErr = dup(STDERR_FILENO);
    int SavedIn = dup(STDIN_FILENO);
    int SavedCwd = open(".", O_RDONLY);

    dup2(OutFd, STDOUT_FILENO);
    dup2(OutFd, STDERR_FILENO);

    int InFd = open(InPath, O_RDONLY);

    if (InFd >= 0)
    {
        dup2(InFd, STDIN_FILENO);
        close(InFd);
    }

    setvbuf(stdout, NULL, _IONBF, 0);
    setvbuf(stderr, NULL, _IONBF, 0);

    if (vfsDir != NULL)
        chdir(vfsDir);

    int ExitValue = RunPicocChild(source);

    fflush(stdout);
    fflush(stderr);

    dup2(SavedOut, STDOUT_FILENO);
    dup2(SavedErr, STDERR_FILENO);
    dup2(SavedIn, STDIN_FILENO);

    if (SavedCwd >= 0)
    {
        fchdir(SavedCwd);
        close(SavedCwd);
    }

    close(SavedOut);
    close(SavedErr);
    close(SavedIn);
    close(OutFd);

    /* replay the captured output through the callback */
    InFd = open(OutPath, O_RDONLY);

    if (InFd >= 0)
    {
        char Chunk[4096];
        ssize_t n;

        while ((n = read(InFd, Chunk, sizeof(Chunk))) > 0)
        {
            Chunk[n] = '\0';
            if (onOutput != NULL)
                onOutput(Chunk, context);
        }

        close(InFd);
    }

    unlink(InPath);
    unlink(OutPath);

    *outExitValue = ExitValue;
    return 0;
}

int PlaygroundRunProgram(const char *vfsDir,
                         const char *source,
                         const char *stdinText,
                         int timeoutSeconds,
                         PlaygroundOutputFn onOutput,
                         void *context,
                         int *outExitValue,
                         int *outTimedOut,
                         char *errText,
                         int errTextLen)
{
    int OutPipe[2];
    pid_t ChildPid;

    if (source == NULL)
        source = "";

    if (stdinText == NULL)
        stdinText = "";

    if (timeoutSeconds <= 0)
        timeoutSeconds = PLAYGROUND_DEFAULT_TIMEOUT;

    /* Set up the shared camera state in this (parent) process before fork so
     * the child's cam_* calls are visible to the renderer here. */
    PlaygroundCameraPrepareRun();

    if (outExitValue != NULL)
        *outExitValue = -1;

    if (outTimedOut != NULL)
        *outTimedOut = 0;

    if (errText != NULL && errTextLen > 0)
        errText[0] = '\0';

    char InPath[512];

    WriteStdinFile(stdinText, InPath, sizeof(InPath));

#if !TARGET_OS_SIMULATOR
    /* iOS device: the sandbox terminates apps that call fork(), so the
     * interpreter runs in this process and streams output from its capture
     * file when the program finishes. */
    return RunInProcess(vfsDir, source, InPath, onOutput, context, outExitValue, errText, errTextLen);
#else
    if (pipe(OutPipe) != 0)
    {
        HOST_SET_ERR("could not create pipe: %s", strerror(errno));
        unlink(InPath);
        return -1;
    }

    fflush(NULL);
    ChildPid = fork();

    if (ChildPid < 0)
    {
        /* fork unavailable: fall back to an in-process run (no timeout) */
        close(OutPipe[0]);
        close(OutPipe[1]);
        return RunInProcess(vfsDir, source, InPath, onOutput, context, outExitValue, errText, errTextLen);
    }

    if (ChildPid == 0)
    {
        /* child: capture output, take over stdin, run the program, exit */
        dup2(OutPipe[1], STDOUT_FILENO);
        dup2(OutPipe[1], STDERR_FILENO);
        close(OutPipe[0]);
        close(OutPipe[1]);

        int InFd = open(InPath, O_RDONLY);

        if (InFd >= 0)
        {
            dup2(InFd, STDIN_FILENO);
            close(InFd);
        }

        if (vfsDir != NULL && chdir(vfsDir) != 0)
        {
            /* the sandbox directory is missing; stay where we are */
        }

        setvbuf(stdout, NULL, _IONBF, 0);
        setvbuf(stderr, NULL, _IONBF, 0);

        int ExitValue = RunPicocChild(source);

        _exit(ExitValue);
    }

    /* parent */
    close(OutPipe[1]);
    gChildPid = ChildPid;

    int TimedOut = 0;
    int Done = 0;
    time_t StartTime = time(NULL);
    struct pollfd Pfd;
    char Buf[4096];

    while (!Done)
    {
        Pfd.fd = OutPipe[0];
        Pfd.events = POLLIN;
        Pfd.revents = 0;

        int Ready = poll(&Pfd, 1, 200);

        if (Ready > 0)
        {
            ssize_t n = read(OutPipe[0], Buf, sizeof(Buf) - 1);

            if (n > 0)
            {
                Buf[n] = '\0';

                if (onOutput != NULL)
                    onOutput(Buf, context);
            }
            else
                Done = 1;   /* EOF - the child is done writing */
        }
        else if (time(NULL) - StartTime >= timeoutSeconds && !TimedOut)
        {
            TimedOut = 1;
            kill(ChildPid, SIGKILL);
            /* keep draining until EOF */
        }
    }

    close(OutPipe[0]);

    int Status = 0;

    waitpid(ChildPid, &Status, 0);
    gChildPid = 0;

    if (TimedOut)
    {
        if (onOutput != NULL)
            onOutput("\n[program stopped: ran for more than its time limit]\n", context);
    }
    else if (WIFSIGNALED(Status))
    {
        if (onOutput != NULL)
        {
            char Msg[80];

            snprintf(Msg, sizeof(Msg), "\n[program terminated by signal %d]\n", WTERMSIG(Status));
            onOutput(Msg, context);
        }
    }

    if (outExitValue != NULL)
        *outExitValue = WIFEXITED(Status) ? WEXITSTATUS(Status) : -1;

    if (outTimedOut != NULL)
        *outTimedOut = TimedOut;

    unlink(InPath);
    return 0;
#endif
}

void PlaygroundStopProgram(void)
{
    pid_t Pid = gChildPid;

    if (Pid > 0)
        kill(Pid, SIGKILL);
}
