/* Host test for data_check. SPDX-License-Identifier: MIT */
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#include "data_check.h"

static char zip[512], json[512], message[256];

static void write_file(const char *path, const char *text, size_t length) {
    FILE *file = fopen(path, "wb");
    assert(file);
    fwrite(text, 1, length, file);
    fclose(file);
}

static bool check(void) {
    message[0] = '\0';
    return data_check(zip, json, 20, message, sizeof message);
}

int main(void) {
    char dir[] = "/tmp/data_check.XXXXXX";
    assert(mkdtemp(dir));
    snprintf(zip, sizeof zip, "%s/data.zip", dir);
    snprintf(json, sizeof json, "%s/data.json", dir);

    assert(!check() && strstr(message, "No game data"));

    write_file(zip, "0123456789", 10);
    assert(!check() && strstr(message, "data.json is missing"));

    write_file(json, "{\"schema_version\":1}", 20);
    assert(!check() && strstr(message, "another version"));

    const char *old_version = "{\"data_version\": 19, \"archive_size\": 10}";
    write_file(json, old_version, strlen(old_version));
    assert(!check() && strstr(message, "another version"));

    const char *no_size = "{\"data_version\": 20}";
    write_file(json, no_size, strlen(no_size));
    assert(!check() && strstr(message, "no archive size"));

    const char *json_text = "{\n  \"data_version\": 20,\n  \"archive_size\" : 12,\n  \"layout\": \"x\"\n}";
    write_file(json, json_text, strlen(json_text));
    assert(!check() && strstr(message, "10 of 12 bytes"));

    write_file(zip, "0123456789AB", 12);
    assert(check());

    unlink(zip);
    assert(!check() && strstr(message, "data.zip is missing"));

    unlink(json);
    rmdir(dir);
    puts("data_check: ok");
    return 0;
}
