/*
 * Chronicle Two for the PlayStation 5 - volk's implementation.
 *
 * RADV is linked into the title and exports only vk_icdGetInstanceProcAddr. Every vk* call in the
 * game goes through volk's pointers (ps5-game.cmake force-includes volk.h with VK_NO_PROTOTYPES),
 * loaded by kazarov.patch's renderer.cpp: volkInitializeCustom, volkLoadInstance, volkLoadDevice.
 *
 * SPDX-License-Identifier: MIT
 */
#define VOLK_IMPLEMENTATION
#include "volk.h"
