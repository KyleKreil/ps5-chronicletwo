/*
 * Chronicle Two for the PlayStation 5 - NAME=value lines from /app0/env.txt.
 *
 * SPDX-License-Identifier: MIT
 */
#pragma once
#include <stdio.h>

typedef void (*env_file_set_fn)(const char *name, const char *value, void *user);

/* Calls set for each NAME=value line ('#' comments, blank and malformed lines skipped,
 * CR/LF stripped). Returns how many lines were applied. */
int env_file_apply(FILE *file, env_file_set_fn set, void *user);
