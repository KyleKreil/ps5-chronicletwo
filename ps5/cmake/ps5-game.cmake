# Chronicle Two for the PlayStation 5 - what the console adds to ChronicleTwo's own build.
#
# ps5/tools/build.sh configures vendor/ChronicleTwo with the payload SDK's toolchain and names this
# file as CMAKE_PROJECT_chronicletwo_INCLUDE: CMake includes it right after the top-level project()
# call, before the port looks for its dependencies. It provides:
#
#   SDL3     .deps/SDL, patched (setup-sdl.sh), with the console drivers in ps5/sdl
#   Vulkan   RADV's headers and volk: every vk* is a volk pointer (ps5/src/volk_ps5.c, startup.c)
#   Iconv    GNU libiconv built for the console (setup-libiconv.sh)
#   FFmpeg   the console's static LGPL build (setup-ffmpeg.sh), through KZ_FFMPEG_DIR
#   Rust     kazarov_core for x86_64-unknown-freebsd (ps5/rust, kazarov.patch's KazarovRust.cmake)
#
# and makes the game's link PS5_Vulkan's (ps5/tools/link-title.sh, with RADV).
#
# SPDX-License-Identifier: MIT

foreach(required PS5_PORT_DIR PS5_VULKAN_DIR PS5_PAYLOAD_SDK SDL_DIR VOLK_DIR ICONV_DIR KZ_FFMPEG_DIR)
    if(NOT ${required})
        message(FATAL_ERROR "ps5-game.cmake: ${required} is not set (use ps5/tools/build.sh)")
    endif()
endforeach()
set(ps5 ${PS5_PORT_DIR}/ps5)

# The top level is project(chronicletwo NONE); the console layer and SDL are C
enable_language(C CXX)

# What the port builds, and how, on the console
set(PLATFORM PC CACHE STRING "" FORCE)
set(KZ_PS5 ON CACHE BOOL "" FORCE)
set(CT_BUILD_TESTS OFF CACHE BOOL "" FORCE)
set(CT_ENABLE_TRACY OFF CACHE BOOL "" FORCE)
# no LTO: the objects go to PS5_Vulkan's link recipe, not through clang's driver
set(CT_LTO off CACHE STRING "" FORCE)
set(CT_X86_64_LEVEL znver2 CACHE STRING "" FORCE)
set(CT_SYMBOLS off CACHE STRING "" FORCE)
# cpptrace does not build for the console: ps5/cpptrace stands in for it (crash frames come from klog,
# ps5/tools/run.sh)
set(FETCHCONTENT_SOURCE_DIR_CPPTRACE ${ps5}/cpptrace CACHE PATH "" FORCE)

# No C++ modules in the port: no scan for them either. (CMake's scan runs clang-scan-deps on the
# compile line, without the SDK compiler's sysroot and include paths, and finds no header.)
set(CMAKE_CXX_SCAN_FOR_MODULES OFF)

# -fno-omit-frame-pointer: the console's crash backtraces are frame-pointer walks
add_compile_options(-g1 -ffunction-sections -fdata-sections -fno-omit-frame-pointer -march=znver2)
# Clang's PS5 target has C++ exceptions and RTTI off by default; the port throws and uses typeid
add_compile_options($<$<COMPILE_LANGUAGE:CXX>:-fexceptions> $<$<COMPILE_LANGUAGE:CXX>:-frtti>)
# The SDK's libc++ is LLVM 18's, where std::jthread and std::stop_token are still experimental:
# link-title.sh links libc++experimental.a
add_compile_options($<$<COMPILE_LANGUAGE:CXX>:-fexperimental-library>)
# An init array, in the order the source has (ps5/tools/cc-init-array.sh has the reason)
set(CMAKE_C_COMPILER_LAUNCHER sh ${ps5}/tools/cc-init-array.sh)
set(CMAKE_CXX_COMPILER_LAUNCHER sh ${ps5}/tools/cc-init-array.sh)

# Vulkan: RADV's headers and volk, no loader. VK_NO_PROTOTYPES and the forced volk.h make every vk*
# the game names one of volk's pointers.
set(radv_include ${PS5_VULKAN_DIR}/.deps/native/radv-release/include)
add_library(Vulkan::Vulkan INTERFACE IMPORTED GLOBAL)
target_include_directories(Vulkan::Vulkan INTERFACE ${radv_include} ${VOLK_DIR})
# (VK_ENABLE_BETA_EXTENSIONS: Kazarov's gfx/requirements.hpp defines it before it includes Vulkan,
# but the forced volk.h includes Vulkan first)
target_compile_definitions(Vulkan::Vulkan INTERFACE VK_NO_PROTOTYPES VK_ENABLE_BETA_EXTENSIONS)
target_compile_options(Vulkan::Vulkan INTERFACE "SHELL:-include ${VOLK_DIR}/volk.h")
set(Vulkan_FOUND TRUE)

# The console layer: klog, the pad, audio out, the libc names a title cannot import, the start-up
# (environment, volk), the crash reports, emulated TLS and the libc functions Rust's std imports
add_library(ps5_platform STATIC ${ps5}/src/platform.c ${ps5}/src/shims.c ${ps5}/src/startup.c
    ${ps5}/src/report.c ${ps5}/src/terminate.cpp ${ps5}/src/emutls.c ${ps5}/src/env_file.c ${ps5}/src/data_check.c ${ps5}/src/volk_ps5.c
    ${ps5}/rust/compat.c)
target_include_directories(ps5_platform PUBLIC ${ps5}/src)
target_include_directories(ps5_platform PRIVATE ${SDL_DIR}/include ${radv_include} ${VOLK_DIR})
target_compile_definitions(ps5_platform PRIVATE VK_NO_PROTOTYPES)
file(READ ${ps5}/sce_sys/param.json param_json)
string(JSON PS5_TITLE_NAME GET "${param_json}" localizedParameters en-US titleName)
target_compile_definitions(ps5_platform PRIVATE "PS5_TITLE_NAME=\"${PS5_TITLE_NAME}\"")
file(READ ${PS5_PORT_DIR}/vendor/ChronicleTwo/tools/kazarov/data_version.json data_version_json)
string(JSON PS5_DATA_VERSION GET "${data_version_json}" data_version)
target_compile_definitions(ps5_platform PRIVATE "PS5_DATA_VERSION=${PS5_DATA_VERSION}ULL")
set_target_properties(ps5_platform PROPERTIES ARCHIVE_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR})
# By its file, not its target: it is linked whole into the title (below)
set(ps5_platform_archive ${CMAKE_BINARY_DIR}/libps5_platform.a)

# SDL3: threads, time and files as a FreeBSD has them; video, audio and the pad from ps5/sdl
set(SDL_PS5_PORT_DIR ${ps5}/sdl CACHE INTERNAL "")
set(SDL_PS5_PLATFORM_DIR ${ps5}/src CACHE INTERNAL "")
set(SDL_STATIC ON CACHE BOOL "" FORCE)
# no X11 and no Wayland, on purpose
set(SDL_UNIX_CONSOLE_BUILD ON CACHE BOOL "" FORCE)
foreach(off SDL_SHARED SDL_TEST_LIBRARY SDL_TESTS SDL_EXAMPLES SDL_INSTALL
        SDL_X11 SDL_WAYLAND SDL_KMSDRM SDL_RPI SDL_ROCKCHIP SDL_VIVANTE SDL_OFFSCREEN SDL_DUMMYVIDEO
        SDL_OPENGL SDL_OPENGLES SDL_VULKAN SDL_RENDER_VULKAN SDL_GPU SDL_RENDER_GPU SDL_CAMERA SDL_OPENVR
        SDL_OSS SDL_ALSA SDL_JACK SDL_PIPEWIRE SDL_PULSEAUDIO SDL_SNDIO SDL_DISKAUDIO SDL_DUMMYAUDIO
        SDL_DBUS SDL_IBUS SDL_LIBURING SDL_LIBUDEV SDL_HIDAPI SDL_HIDAPI_LIBUSB SDL_VIRTUAL_JOYSTICK
        SDL_DLOPEN_NOTES SDL_DEPS_SHARED SDL_ASSEMBLY_UNUSED)
    set(${off} OFF CACHE BOOL "" FORCE)
endforeach()
add_subdirectory(${SDL_DIR} ${CMAKE_BINARY_DIR}/sdl EXCLUDE_FROM_ALL)
if(NOT TARGET SDL3::SDL3)
    add_library(SDL3::SDL3 ALIAS SDL3-static)
endif()

# stb_image.h: Kazarov downloads it into the build tree (kz_port/vendor), but the SDK's toolchain
# file confines find_path to its sysroot, so port/CMakeLists.txt's search never looks there
set(CT_STB_IMAGE_INCLUDE_DIR ${CMAKE_BINARY_DIR}/kz_port/vendor CACHE PATH "" FORCE)

# Iconv: the console's libc has none
set(Iconv_INCLUDE_DIR ${ICONV_DIR}/include CACHE PATH "" FORCE)
set(Iconv_LIBRARY ${ICONV_DIR}/lib/libiconv.a CACHE FILEPATH "" FORCE)
set(Iconv_IS_BUILT_IN FALSE CACHE BOOL "" FORCE)

# Rust: the console target, with the nightly toolchain -Zbuild-std needs (build.sh exports
# CARGO_UNSTABLE_BUILD_STD; tools/kazarov/.cargo/config.toml has the compilers and flags)
set(Rust_CARGO_TARGET x86_64-unknown-freebsd CACHE STRING "" FORCE)
set(Rust_TOOLCHAIN nightly CACHE STRING "" FORCE)

# The link: every object and archive CMake would hand the linker goes to PS5_Vulkan's recipe
# instead (RADV, the platform layer, the CRT, the fake SELF)
set(CMAKE_CXX_LINK_EXECUTABLE
    "bash ${ps5}/tools/link-title.sh ${CMAKE_BINARY_DIR} ${PS5_VULKAN_DIR} ${PS5_PAYLOAD_SDK} --whole-archive ${ps5_platform_archive} --no-whole-archive <OBJECTS> <LINK_LIBRARIES>")
# (the start-up constructor in the platform archive has no caller: hence whole. And first: the
# initialisers run in link order, and volk must be set before anything calls Vulkan)

# The platform archive is named by its file in the link, so the game does not depend on it by
# itself (the game's target exists once port/CMakeLists.txt has run)
function(ps5_late_fixes)
    add_dependencies(darkchronicle ps5_platform)
    set_property(TARGET darkchronicle APPEND PROPERTY LINK_DEPENDS ${ps5_platform_archive})
endfunction()
cmake_language(DEFER DIRECTORY ${CMAKE_SOURCE_DIR} CALL ps5_late_fixes)
