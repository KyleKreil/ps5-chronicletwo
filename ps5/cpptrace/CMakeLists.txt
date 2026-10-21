# Chronicle Two for the PlayStation 5 - cpptrace's place on the console.
#
# cpptrace knows Windows, Linux and Apple and stops at anything else (src/platform/platform.hpp:
# "Unexpected platform"). ps5-game.cmake points FETCHCONTENT_SOURCE_DIR_CPPTRACE here, so the port's
# crash.cmake builds this instead: the part of cpptrace's API port/src/crash uses, without a tracer.
# The crash report loses its symbolised stack; the console log (ps5/tools/run.sh) has the crash.
#
# SPDX-License-Identifier: MIT
cmake_minimum_required(VERSION 3.25)
project(cpptrace LANGUAGES CXX)

add_library(cpptrace INTERFACE)
add_library(cpptrace::cpptrace ALIAS cpptrace)
target_include_directories(cpptrace INTERFACE ${CMAKE_CURRENT_SOURCE_DIR}/include)
