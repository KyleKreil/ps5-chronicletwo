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
 * written through to the disk, and so are the steps between them (ps5_mark).
 *
 * Past boot, a watch thread reports the title's memory once a second, and closes the title when
 * PS5_DEADLINE seconds pass without it closing itself: 8 by default, so a staged launch that
 * runs away (memory taken until the console stalls) ends long before the console does. With
 * PS5_STAGE=full there is no deadline unless PS5_DEADLINE sets one.
 *
 * SPDX-License-Identifier: MIT
 */
#include "stage.h"

#include "platform.h"

#include <ps5platform/heap.h>
#include <ps5platform/kernel.h>

#include <fcntl.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

/* platform.c: asks the shell to close the title, and never returns */
void catchReturnFromMain(int status);

static const char *const stages[] = {"boot", "data", "window", "vulkan", "frame", "full"};

/* The last stage or step reached, for the watch */
static _Atomic(const char *) last = "boot";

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
   char text[256];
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
ps5_mark(const char *name)
{
   atomic_store(&last, name);
   char line[96];
   snprintf(line, sizeof(line), "step %s", name);
   note(line);
}

void
ps5_stage(const char *name)
{
   atomic_store(&last, name);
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

static double deadline;

static void *
watch(void *unused)
{
   (void)unused;
   const double start = now_seconds();
   const size_t mib = (size_t)1 << 20;
   for (;;) {
      sleep(1);
      const double elapsed = now_seconds() - start;
      struct ps5_heap_stats heap = {0};
      ps5_heap_stats(&heap);
      size_t flexible = 0, direct = 0;
      int64_t direct_start = 0;
      (void)sceKernelAvailableFlexibleMemorySize(&flexible);
      (void)sceKernelAvailableDirectMemorySize(0, sceKernelGetDirectMemorySize(), PS5_KERNEL_DIRECT_ALIGNMENT,
                                               &direct_start, &direct);
      char line[192];
      snprintf(line, sizeof(line),
               "watch %.0fs: heap %zu MiB (peak %zu, %u arenas, %llu to libc), direct free %zu MiB, "
               "flexible free %zu MiB, last %s",
               elapsed, heap.mapped_bytes / mib, heap.peak_bytes / mib, heap.arenas, heap.libc_fallbacks,
               direct / mib, flexible / mib, atomic_load(&last));
      note(line);
      if (deadline > 0 && elapsed >= deadline) {
         note("deadline passed: closing the title");
         catchReturnFromMain(0);
      }
   }
   return NULL;
}

void
ps5_watch_start(void)
{
   const char *setting = getenv("PS5_DEADLINE");
   deadline = setting && *setting ? atof(setting) : ps5_stage_is("full") ? 0 : 8;
   char line[64];
   snprintf(line, sizeof(line), "watch starts (deadline %.0f s)", deadline);
   note(line);
   pthread_t thread;
   if (pthread_create(&thread, NULL, watch, NULL) == 0)
      pthread_detach(thread);
   else
      note("watch: no thread");
}
