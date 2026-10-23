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

/* The title's way out from exit(): recorded, then the shell is asked to close it (an exit() of
 * its own the console reports as a crash). Registered with atexit by the start-up. */
void ps5_stage_exit(void);

#ifdef __cplusplus
}
#endif
