/**
 * @file hook.hpp
 * @brief Report a single UE4SS callback removal without changing the owner's ID.
 */
#pragma once

#include <Unreal/Hooks/Hooks.hpp>

namespace modfw {
/** @brief Separate a rejected removal from an exception at the UE4SS boundary. */
enum class UnregisterResult { Removed, Rejected, Exception };

/**
 * @brief Request removal of an already registered callback.
 * @param[in] id Valid callback identifier owned by the caller.
 * @return The observed outcome. No exception escapes this function.
 * @note The module retains responsibility for draining callbacks, ID lifetime and unload.
 */
[[nodiscard]] inline auto unregister_callback(RC::Unreal::Hook::GlobalCallbackId id) noexcept
    -> UnregisterResult {
    try {
        return RC::Unreal::Hook::UnregisterCallback(id) ? UnregisterResult::Removed
                                                        : UnregisterResult::Rejected;
    } catch (...) {
        return UnregisterResult::Exception;
    }
}
}  // namespace modfw
