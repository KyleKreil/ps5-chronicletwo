/*
 * Chronicle Two for the PlayStation 5 - start-up stages: how far a launch goes (stage.c).
 *
 * SPDX-License-Identifier: MIT
 */
#pragma once

#ifdef __cplusplus
extern "C" {
#endif

/* A stage of the start-up is reached: a line in klog and in /app0/userdata/stage.log, and, when
 * it is the stage /app0/env.txt's PS5_STAGE names (boot if none), the title closes cleanly. */
void ps5_stage(const char *name);

/* Whether PS5_STAGE names this stage. */
int ps5_stage_is(const char *name);

/* A step on the way, without a stop: a line in klog and stage.log, and the step the watch reports. */
void ps5_mark(const char *name);

/* The watch: once a second, the heap, the free direct and flexible memory and the last step, to
 * klog and stage.log; and the title closes when PS5_DEADLINE seconds pass (8 by default, none for
 * PS5_STAGE=full). Started by the start-up once the boot stage is passed. */
void ps5_watch_start(void);

/* The title's way out from exit(): recorded, then the shell is asked to close it (an exit() of
 * its own the console reports as a crash). Registered with atexit by the start-up. */
void ps5_stage_exit(void);

#ifdef __cplusplus
}
#endif
