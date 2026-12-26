// Starts the decoder. C's way of starting a program takes lists of pointers to text, which Rattle's proof
// check has no honest words for. So this one step is in C.

#include <spawn.h>
#include <stddef.h>
#include <sys/types.h>

// Runs the program at `path` with one word. Its input and output are these two open files, and it gets none of our
// settings. Both texts end with a zero byte, which their lengths count. Returns 0 and the new process's number,
// or an error's number.
int rattleamp_start(const char *path, size_t path_length, const char *word, size_t word_length, int input, int output, int *pid) {
    (void)path_length, (void)word_length;
    char *const arguments[] = { (char *)path, (char *)word, NULL };
    char *const environment[] = { NULL };
    posix_spawn_file_actions_t actions;
    pid_t child = 0;
    int result = posix_spawn_file_actions_init(&actions);
    if (result != 0) return result;
    result = posix_spawn_file_actions_adddup2(&actions, input, 0);
    if (result == 0) result = posix_spawn_file_actions_adddup2(&actions, output, 1);
    if (result == 0) result = posix_spawn(&child, path, &actions, NULL, arguments, environment);
    posix_spawn_file_actions_destroy(&actions);
    if (result == 0) *pid = child;
    return result;
}
