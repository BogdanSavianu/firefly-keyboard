// Leaves an empty file before any other code of ours runs, named after this process. `Crumbs` takes it away once the keyboard is ready, so one that is
// still there belongs to a keyboard that never got that far.
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

__attribute__((constructor)) static void begin(void) {
    const char *home = getenv("HOME");
    char path[1024];
    if (!home || snprintf(path, sizeof path, "%s/Library/start-%d", home, getpid()) >= (int)sizeof path) return;
    int file = open(path, O_CREAT | O_WRONLY | O_TRUNC, 0600);
    if (file >= 0) close(file);
}
