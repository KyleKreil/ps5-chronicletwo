/*
 * Chronicle Two for the PlayStation 5 - what a crash says, said where it survives (report.c).
 *
 * SPDX-License-Identifier: MIT
 */
#pragma once

#ifdef __cplusplus
extern "C" {
#endif

/* One line straight to klog and to /app0/userdata/crash.log: no pipe, no thread. */
void ps5_report(const char *text);

/* The caller's stack, a line a frame, named from /app0/symbols.txt. */
void ps5_report_here(void);

/* Fatal signals reported, frames and all, before the console's own crash record. */
void ps5_report_signals(void);

/* All of it: the signals, uncaught C++ exceptions (terminate.cpp). Called once the game's own
 * crash handler is in place, so these come first. */
void ps5_report_install(void);

/* The game's own exit() calls (an error, --frames) close the title as the shell expects: an exit() of
 * its own the console reports as a crash. Registered with atexit by the start-up. */
void ps5_exit(void);

#ifdef __cplusplus
}
#endif
