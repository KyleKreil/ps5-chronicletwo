/* Host test for env_file_apply. SPDX-License-Identifier: MIT */
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "env_file.h"

static char names[8][64], values[8][256];
static int count;

static void record(const char *name, const char *value, void *user) {
    (void)user;
    snprintf(names[count], sizeof names[count], "%s", name);
    snprintf(values[count], sizeof values[count], "%s", value);
    count++;
}

int main(void) {
    const char *text = "# comment\nDC2_JUMP=town:0\r\n=bad\nnoequals\nDC2_LOG=debug,gfx=trace\n\nEMPTY=\n";
    FILE *file = fmemopen((void *)text, strlen(text), "r");
    assert(file);
    int applied = env_file_apply(file, record, NULL);
    fclose(file);
    assert(applied == 3);
    assert(strcmp(names[0], "DC2_JUMP") == 0 && strcmp(values[0], "town:0") == 0);
    assert(strcmp(names[1], "DC2_LOG") == 0 && strcmp(values[1], "debug,gfx=trace") == 0);
    assert(strcmp(names[2], "EMPTY") == 0 && strcmp(values[2], "") == 0);
    puts("env_file: ok");
    return 0;
}
