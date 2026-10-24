/*
 * Chronicle Two for the PlayStation 5 - an uncaught C++ exception, reported before the end.
 *
 * The game's own terminate handler (port/src/crash) writes its report through a writer thread,
 * which on the console has not got as far as a file. This one says the exception's type and
 * message, and the stack, through ps5_report first, then hands over to it.
 *
 * SPDX-License-Identifier: MIT
 */
#include "report.h"

#include <cxxabi.h>

#include <cstdio>
#include <cstdlib>
#include <exception>
#include <typeinfo>

namespace {

std::terminate_handler previous = nullptr;

[[noreturn]] void OnTerminate() {
    char line[512];
    if (std::exception_ptr current = std::current_exception()) {
        const std::type_info *type = abi::__cxa_current_exception_type();
        int                   status = 0;
        char *demangled = type != nullptr ? abi::__cxa_demangle(type->name(), nullptr, nullptr, &status) : nullptr;
        const char *name = demangled != nullptr ? demangled : type != nullptr ? type->name() : "?";
        try {
            std::rethrow_exception(current);
        } catch (const std::exception &error) {
            std::snprintf(line, sizeof(line), "uncaught exception %s: %s", name, error.what());
        } catch (...) {
            std::snprintf(line, sizeof(line), "uncaught exception %s", name);
        }
        std::free(demangled);
    } else {
        std::snprintf(line, sizeof(line), "std::terminate without an exception");
    }
    ps5_report(line);
    ps5_report_here();
    if (previous != nullptr) {
        previous();
    }
    std::abort();
}

} // namespace

extern "C" void ps5_report_install(void) {
    ps5_report_signals();
    previous = std::set_terminate(OnTerminate);
}
