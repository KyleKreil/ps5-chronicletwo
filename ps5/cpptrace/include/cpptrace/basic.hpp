/*
 * Chronicle Two for the PlayStation 5 - the part of cpptrace's API the port uses, without a tracer
 * (ps5/cpptrace/CMakeLists.txt has why): no frames of its own, and resolve() gives addresses only.
 *
 * SPDX-License-Identifier: MIT
 */
#pragma once

#include <cstddef>
#include <cstdint>
#include <optional>
#include <string>
#include <vector>

namespace cpptrace {

using frame_ptr = std::uintptr_t;

template <typename T>
using nullable = std::optional<T>;

struct stacktrace_frame {
    frame_ptr               raw_address = 0;
    frame_ptr               object_address = 0;
    nullable<std::uint32_t> line;
    nullable<std::uint32_t> column;
    std::string             filename;
    std::string             symbol;
    bool                    is_inline = false;
};

struct stacktrace {
    std::vector<stacktrace_frame> frames;
};

struct raw_trace {
    std::vector<frame_ptr> frames;

    stacktrace resolve() const {
        stacktrace trace;
        for (frame_ptr address : frames) {
            trace.frames.push_back(stacktrace_frame{.raw_address = address});
        }
        return trace;
    }
};

inline raw_trace generate_raw_trace(std::size_t = 0) { return {}; }
inline raw_trace generate_raw_trace(std::size_t, std::size_t) { return {}; }

} // namespace cpptrace
