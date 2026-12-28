/*
 * Chronicle Two for the PlayStation 5 - what runs before the game's main.
 *
 * ChronicleTwo's main is upstream's (vendor/ChronicleTwo/port/src/main.cpp), so the console's
 * start-up is a constructor. A title sees /app0 (= /data/homebrew/PPSA98989) and nothing else of
 * /data. The game root is the parent of DC2_DATA (port/src/platform/firstrun.cpp), so:
 *
 *   /app0/data.zip, /app0/data.json   dc2data's extraction, made on your computer (ps5/tools/extract-data.sh)
 *   /app0/userdata/                    saves/, config, logs
 *   /app0/env.txt                      optional NAME=value lines (DC2_JUMP, DC2_LOG, DC2_FAST_LOAD, ...)
 *
 * It also points volk at RADV before anything calls Vulkan.
 *
 * SPDX-License-Identifier: MIT
 */
#include <SDL3/SDL_stdinc.h>

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#include "data_check.h"
#include "env_file.h"
#include "platform.h"
#include "report.h"
#include "volk.h"

/* RADV, linked into the title: its one export (PS5_Vulkan/radv/radv_smoke.c) */
PFN_vkVoidFunction vk_icdGetInstanceProcAddr(VkInstance instance, const char *name);

/* Both copies of the environment: the console's libc keeps what setenv sets apart from the
 * `environ` SDL copies. */
static void
set(const char *name, const char *value, int overwrite)
{
   setenv(name, value, overwrite);
   SDL_SetEnvironmentVariable(SDL_GetEnvironment(), name, value, overwrite != 0);
}

static void
set_from_file(const char *name, const char *value, void *user)
{
   (void)user;
   set(name, value, 1);
   say("env.txt: %s=%s", name, value);
}

struct notify_request {
   char reserved[45];
   char message[3075];
};
int sceKernelSendNotificationRequest(int device, struct notify_request *request, size_t size, int blocking);

static void
check_data(void)
{
   const char *data = getenv("DC2_DATA");
   if (!data || strcmp(data, "/app0/data") != 0)
      return;
   char problem[256];
   if (data_check("/app0/data.zip", "/app0/data.json", PS5_DATA_VERSION, problem, sizeof problem))
      return;
   say("%s", problem);
   struct notify_request request;
   memset(&request, 0, sizeof request);
   snprintf(request.message, sizeof request.message, "%s: %s", PS5_TITLE_NAME, problem);
   sceKernelSendNotificationRequest(0, &request, sizeof request, 0);
}

__attribute__((constructor)) static void
ps5_startup(void)
{
   platform_init(PS5_TITLE_NAME);
   mkdir("/app0/userdata", 0777);
   mkdir("/app0/userdata/saves", 0777);
   set("HOME", "/app0/userdata", 1);
   set("XDG_DATA_HOME", "/app0/userdata", 1);
   set("XDG_CONFIG_HOME", "/app0/userdata", 1);
   set("DC2_DATA", "/app0/data", 1);
   set("DC2_SAVE", "/app0/userdata/saves", 1);
   (void)chdir("/app0/userdata");

   FILE *file = fopen("/app0/env.txt", "r");
   if (file) {
      env_file_apply(file, set_from_file, NULL);
      fclose(file);
   }
   check_data();

   /* Registered first, so it runs last, after the game's own handlers */
   atexit(ps5_exit);

   /* Every vk* in the game is a volk pointer: the global commands from here, the instance's and the
    * device's once the renderer has them (kazarov.patch, src/cpp/gfx/renderer.cpp) */
   volkInitializeCustom(vk_icdGetInstanceProcAddr);
}
