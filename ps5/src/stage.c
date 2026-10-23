/*
 * Chronicle Two for the PlayStation 5 - start-up stages: how far a launch goes.
 *
 * Each step towards the GPU is a stage of its own, and the title stops cleanly after the one
 * /app0/env.txt names, as PS5_STAGE=<stage>:
 *
 *   boot     the start-up (startup.c): klog and userdata/ work, nothing else   (the default)
 *   data     ... and data.zip and data.json open and check out                (port/src/main.cpp)
 *   window   ... and SDL's window and the pad are up                          (port/src/main.cpp)
 *   vulkan   ... and RADV's instance and device exist, before any GPU work     (gfx/renderer.cpp)
 *   frame    ... and the first frame is drawn                                 (port/src/main.cpp)
 *   full     no stop: the game
 *
 * An unknown name is boot. Every stage reached is a line in klog and in /app0/userdata/stage.log,
 * written through to the disk.
 *
 * SPDX-License-Identifier: MIT
 */
#include "stage.h"

#include "platform.h"

#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

/* platform.c: asks the shell to close the title, and never returns */
void catchReturnFromMain(int status);

static const char *const stages[] = {"boot", "data", "window", "vulkan", "frame", "full"};

static const char *
target(void)
{
   const char *name = getenv("PS5_STAGE");
   for (size_t i = 0; name && i < sizeof(stages) / sizeof(stages[0]); i++) {
      if (strcmp(name, stages[i]) == 0)
         return stages[i];
   }
   return "boot";
}

static void
note(const char *line)
{
   say("stage: %s", line);
   const int fd = open("/app0/userdata/stage.log", O_WRONLY | O_CREAT | O_APPEND, 0666);
   if (fd < 0)
      return;
   char text[160];
   const int length = snprintf(text, sizeof(text), "%.3f %s\n", now_seconds(), line);
   if (length > 0)
      (void)write(fd, text, length < (int)sizeof(text) ? (size_t)length : sizeof(text) - 1);
   fsync(fd);
   close(fd);
}

int
ps5_stage_is(const char *name)
{
   return strcmp(target(), name) == 0;
}

void
ps5_stage(const char *name)
{
   char line[96];
   snprintf(line, sizeof(line), "reached %s (PS5_STAGE: %s)", name, target());
   note(line);
   if (ps5_stage_is(name)) {
      note("stopping here");
      catchReturnFromMain(0);
   }
}

void
ps5_stage_exit(void)
{
   note("the game exited");
   catchReturnFromMain(0);
}
