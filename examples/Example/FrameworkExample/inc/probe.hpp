/**
 * @file probe.hpp
 * @brief Pure-value reporting for a one-shot engine metadata probe.
 */
#pragma once

namespace probe {
/** @brief No engine pointer is kept in this result. */
enum class Result { Skipped, Missing, Ready };

/**
 * @brief Describe an initialization attempt without exposing engine handles.
 * @param[in] result Outcome of checking the engine class on the game thread.
 * @return A static diagnostic message.
 */
[[nodiscard]] constexpr auto describe(Result result) noexcept -> const wchar_t* {
    switch (result) {
        case Result::Ready:
            return L"Object class available";
        case Result::Missing:
            return L"Object class unavailable";
        default:
            return L"Skipped outside the game thread";
    }
}
}  // namespace probe
