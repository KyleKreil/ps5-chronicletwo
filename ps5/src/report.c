/*
 * Chronicle Two for the PlayStation 5 - what a crash says, said where it survives.
 *
 * Standard error reaches klog through a pipe and a thread (ps5_klog_capture_stderr), so what a
 * dying title writes there last is lost, and a raw write to descriptor 2 (Rust's panic message)
 * never arrives. ps5_report writes straight to klog (sceKernelDebugOutText) and to
 * /app0/userdata/crash.log instead. The crash reports built on it (report.c's fatal signals,
 * terminate.cpp's uncaught exceptions, the Rust panic hook in kazarov.patch) name each frame from
 * /app0/symbols.txt, which ps5/tools/link-title.sh writes beside eboot.bin.
 *
 * SPDX-License-Identifier: MIT
 */
#include "report.h"

#include <fcntl.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <ucontext.h>
#include <unistd.h>

int sceKernelDebugOutText(int channel, const char *text);
/* platform.c: asks the shell to close the title, and never returns */
void catchReturnFromMain(int status);

void
ps5_report(const char *text)
{
   char line[640];
   snprintf(line, sizeof(line), "[" PS5_TITLE_NAME "] %s\n", text);
   sceKernelDebugOutText(0, line);
   const int fd = open("/app0/userdata/crash.log", O_WRONLY | O_CREAT | O_APPEND, 0666);
   if (fd >= 0) {
      (void)write(fd, line, strlen(line));
      fsync(fd);
      close(fd);
   }
}

/* ------------------------------------------------------------- the frames */

enum { MAX_FRAMES = 48, NAME_BYTES = 160 };

struct stack_frame {
   const struct stack_frame *next;
   uintptr_t return_address;
};

/* The frame-pointer chain (the title is built with -fno-omit-frame-pointer), checked as it goes:
 * a frame further on is higher up the same stack. */
static int
walk(uintptr_t pc, uintptr_t frame_pointer, uintptr_t *frames, int max)
{
   int count = 0;
   frames[count++] = pc;
   const struct stack_frame *frame = (const struct stack_frame *)frame_pointer;
   while (count < max && frame != NULL && ((uintptr_t)frame & 7) == 0 && frame->return_address != 0) {
      frames[count++] = frame->return_address;
      const struct stack_frame *next = frame->next;
      if (next <= frame || (uintptr_t)next - (uintptr_t)frame > ((uintptr_t)16 << 20))
         break;
      frame = next;
   }
   return count;
}

/* symbols.txt: "<hex address> <name>" for each function, addresses as linked. The title may be
 * loaded elsewhere: the slide is this function's address against its own line. */
static void
name_frames(const uintptr_t *frames, int count, char names[][NAME_BYTES])
{
   uintptr_t best[MAX_FRAMES] = {0};
   for (int i = 0; i < count; i++)
      names[i][0] = '\0';
   FILE *file = fopen("/app0/symbols.txt", "r");
   if (file == NULL)
      return;
   char line[1024];
   intptr_t slide = 0;
   while (fgets(line, sizeof(line), file)) {
      char *name = strchr(line, ' ');
      if (name != NULL && strncmp(name + 1, "name_frames\n", 12) == 0) {
         slide = (intptr_t)(uintptr_t)name_frames - (intptr_t)strtoull(line, NULL, 16);
         break;
      }
   }
   rewind(file);
   while (fgets(line, sizeof(line), file)) {
      char *name = strchr(line, ' ');
      if (name == NULL)
         continue;
      const uintptr_t address = (uintptr_t)((intptr_t)strtoull(line, NULL, 16) + slide);
      for (int i = 0; i < count; i++) {
         if (address <= frames[i] && address > best[i]) {
            best[i] = address;
            snprintf(names[i], NAME_BYTES, "%s", name + 1);
            names[i][strcspn(names[i], "\n")] = '\0';
         }
      }
   }
   fclose(file);
   for (int i = 0; i < count; i++) {
      if (best[i] != 0 && frames[i] - best[i] > ((uintptr_t)1 << 20))
         names[i][0] = '\0'; /* past the title's code: a system module's */
   }
}

static void
report_frames(const uintptr_t *frames, int count)
{
   static char names[MAX_FRAMES][NAME_BYTES];
   name_frames(frames, count, names);
   for (int i = 0; i < count; i++) {
      char line[NAME_BYTES + 48];
      snprintf(line, sizeof(line), "  #%-2d %016lx %s", i, (unsigned long)frames[i], names[i][0] ? names[i] : "?");
      ps5_report(line);
   }
}

void
ps5_report_here(void)
{
   uintptr_t frames[MAX_FRAMES];
   const int count = walk((uintptr_t)__builtin_return_address(0), (uintptr_t)__builtin_frame_address(1), frames,
                          MAX_FRAMES);
   report_frames(frames, count);
}

/* ------------------------------------------------------------ the signals */

static void
on_fatal_signal(int signal_number, siginfo_t *info, void *context)
{
   const mcontext_t *state = &((const ucontext_t *)context)->uc_mcontext;
   char line[160];
   snprintf(line, sizeof(line), "fatal signal %d at %016lx (address %p)", signal_number, (unsigned long)state->mc_rip,
            info != NULL ? info->si_addr : NULL);
   ps5_report(line);
   uintptr_t frames[MAX_FRAMES];
   report_frames(frames, walk((uintptr_t)state->mc_rip, (uintptr_t)state->mc_rbp, frames, MAX_FRAMES));
   /* Then as before: the console's own crash record */
   signal(signal_number, SIG_DFL);
   raise(signal_number);
}

void
ps5_report_signals(void)
{
   static const int fatal[] = {SIGABRT, SIGSEGV, SIGBUS, SIGILL, SIGFPE, SIGSYS};
   for (size_t i = 0; i < sizeof(fatal) / sizeof(fatal[0]); i++) {
      struct sigaction action;
      memset(&action, 0, sizeof(action));
      action.sa_sigaction = on_fatal_signal;
      action.sa_flags = SA_SIGINFO | SA_RESETHAND;
      sigemptyset(&action.sa_mask);
      sigaction(fatal[i], &action, NULL);
   }
}

/* ------------------------------------------------------------- the exit */

void
ps5_exit(void)
{
   catchReturnFromMain(0);
}
