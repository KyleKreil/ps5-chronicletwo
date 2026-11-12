/*
 * Chronicle Two for the PlayStation 5 - whether data.zip and data.json are there and complete.
 *
 * SPDX-License-Identifier: MIT
 */
#include "data_check.h"

#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>

static const char *
skip_space(const char *at)
{
   while (*at == ' ' || *at == '\t' || *at == '\r' || *at == '\n')
      at++;
   return at;
}

static bool
json_number(const char *text, const char *key, unsigned long long *value)
{
   char quoted[64];
   snprintf(quoted, sizeof quoted, "\"%s\"", key);
   const char *found = strstr(text, quoted);
   if (!found)
      return false;
   const char *at = skip_space(found + strlen(quoted));
   if (*at++ != ':')
      return false;
   at = skip_space(at);
   if (*at < '0' || *at > '9')
      return false;
   char *end;
   errno = 0;
   *value = strtoull(at, &end, 10);
   return errno == 0 && end != at;
}

bool
data_check(const char *zip_path, const char *json_path, unsigned long long data_version,
           char *message, size_t size)
{
   struct stat zip;
   bool have_zip = stat(zip_path, &zip) == 0 && S_ISREG(zip.st_mode);
   struct stat json;
   bool have_json = stat(json_path, &json) == 0 && S_ISREG(json.st_mode);

   if (!have_zip && !have_json) {
      snprintf(message, size, "No game data: copy data.zip and data.json beside eboot.bin");
      return false;
   }
   if (!have_json) {
      snprintf(message, size, "data.json is missing: copy it beside data.zip");
      return false;
   }
   if (!have_zip) {
      snprintf(message, size, "data.zip is missing: copy it beside data.json");
      return false;
   }

   static char text[65536];
   FILE *file = fopen(json_path, "r");
   size_t length = file ? fread(text, 1, sizeof text - 1, file) : 0;
   if (file)
      fclose(file);
   text[length] = '\0';

   unsigned long long version;
   if (!json_number(text, "data_version", &version) || version != data_version) {
      snprintf(message, size, "The game data is from another version: extract the disc again");
      return false;
   }
   unsigned long long expected;
   if (!json_number(text, "archive_size", &expected)) {
      snprintf(message, size, "data.json has no archive size: extract the disc again");
      return false;
   }
   unsigned long long found = (unsigned long long)zip.st_size;
   if (found != expected) {
      snprintf(message, size,
               "data.zip is incomplete: %llu of %llu bytes. Upload it again in binary mode", found,
               expected);
      return false;
   }
   return true;
}
