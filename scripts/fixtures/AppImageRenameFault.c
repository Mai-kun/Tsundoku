#define _GNU_SOURCE
#include <dlfcn.h>
#include <fcntl.h>
#include <signal.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static void *(*resolve_symbol(void))(void *, const char *)
{
    return dlvsym(RTLD_NEXT, "dlsym", "GLIBC_2.2.5");
}

/* Test-only subprocess fault barrier. Match one fixture target and one journal operation. */
static int pause_fixture_rename(const char *source, const char *target)
{
    int (*real_rename)(const char *, const char *) = resolve_symbol()(RTLD_NEXT, "rename");
    const char *fixture_target = getenv("TSUNDOKU_PHASE33_FAULT_TARGET");
    const char *phase = getenv("TSUNDOKU_PHASE33_FAULT_PHASE");
    const char *marker = getenv("TSUNDOKU_PHASE33_FAULT_MARKER");
    if (!fixture_target || !phase || !marker || strcmp(fixture_target, target) != 0)
        return real_rename(source, target);

    const bool install = strcmp(phase, "install-before") == 0 || strcmp(phase, "install-after") == 0;
    const bool after = strcmp(phase, "install-after") == 0 || strcmp(phase, "rollback-after") == 0;
    const char *component = install ? "/pending/incoming/" : "/pending/previous/";
    if (!strstr(source, component))
        return real_rename(source, target);

    int outcome = after ? real_rename(source, target) : 0;
    if (outcome != 0) return outcome;
    int file = open(marker, O_CREAT | O_EXCL | O_WRONLY, 0600);
    if (file != -1) {
        dprintf(file, "%ld\n", (long)getpid());
        close(file);
        raise(SIGSTOP);
    }
    return after ? outcome : real_rename(source, target);
}

int rename(const char *source, const char *target)
{
    return pause_fixture_rename(source, target);
}

void *dlsym(void *handle, const char *symbol)
{
    void *resolved = resolve_symbol()(handle, symbol);
    // NativeAOT LibraryImport resolves libc's handle explicitly and bypasses the
    // default symbol scope. Intercept that lookup only in the allocated fixture.
    if (resolved && strcmp(symbol, "rename") == 0 && getenv("TSUNDOKU_PHASE33_FAULT_TARGET"))
        return pause_fixture_rename;
    return resolved;
}
