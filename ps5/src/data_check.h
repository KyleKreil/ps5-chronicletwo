/*
 * Chronicle Two for the PlayStation 5 - whether data.zip and data.json are there and complete.
 *
 * SPDX-License-Identifier: MIT
 */
#pragma once
#include <stdbool.h>
#include <stddef.h>

/* False with a message for the player when data.json or data.zip is missing, data.json is not
 * data_version, or data.zip's size differs from data.json's archive_size. */
bool data_check(const char *zip_path, const char *json_path, unsigned long long data_version,
                char *message, size_t size);
