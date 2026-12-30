/**
 * @file parameter_layout.hpp
 * @brief Pure bounds checks for reflected function storage.
 */
#pragma once

#include <cstddef>
#include <cstdint>
#include <optional>

namespace modfw {
/**
 * @brief Round the parameter and property spans up to whole aligned storage units.
 * @param[in] parameters Byte count from GetParmsSize.
 * @param[in] properties Byte count initialized by the engine, including locals.
 * @param[in] alignment Minimum alignment reported by the function.
 * @return Unit count, including zero for an empty frame, or nullopt for invalid metadata.
 */
[[nodiscard]] constexpr auto parameter_units(std::int32_t parameters, std::int32_t properties,
                                             std::int32_t alignment) noexcept
    -> std::optional<std::size_t> {
    constexpr std::int32_t kLimit = 1024 * 1024;
    if (parameters < 0 || properties < 0 || parameters > kLimit || properties > kLimit ||
        alignment <= 0 || alignment > static_cast<std::int32_t>(alignof(std::max_align_t)) ||
        (alignment & (alignment - 1)) != 0) {
        return std::nullopt;
    }
    const auto bytes = static_cast<std::size_t>(parameters > properties ? parameters : properties);
    return (bytes + sizeof(std::max_align_t) - 1) / sizeof(std::max_align_t);
}

/**
 * @brief Check a single scalar or container slot without overflowing offset + size.
 * @param[in] bytes Parameter space, excluding locals.
 * @param[in] offset Byte offset of the property.
 * @param[in] size Byte size of the property.
 * @param[in] dimension Static array dimension.
 * @return True for one complete slot inside the parameter span.
 */
[[nodiscard]] constexpr auto parameter_fits(std::int32_t bytes, std::int32_t offset,
                                            std::int32_t size, std::int32_t dimension) noexcept
    -> bool {
    return dimension == 1 && offset >= 0 && size > 0 && offset <= bytes && size <= bytes - offset;
}
}  // namespace modfw
