/*
 * Chronicle Two for the PlayStation 5 - NAME=value lines from /app0/env.txt.
 *
 * SPDX-License-Identifier: MIT
 */
#include "env_file.h"

#include <string.h>

int env_file_apply(FILE *file, env_file_set_fn set, void *user) {
    char line[512];
    int applied = 0;
    while (fgets(line, sizeof line, file)) {
        line[strcspn(line, "\r\n")] = 0;
        char *equals = strchr(line, '=');
        if (line[0] == '#' || !equals || equals == line) {
            continue;
        }
        *equals = 0;
        set(line, equals + 1, user);
        applied++;
    }
    return applied;
}
