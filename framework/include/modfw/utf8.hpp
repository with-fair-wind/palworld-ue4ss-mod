/**
 * @file utf8.hpp
 * @brief Strict Windows UTF-16 to UTF-8 conversion without Unreal dependencies.
 */
#pragma once

#ifndef NOMINMAX
#define NOMINMAX
#endif
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <limits>
#include <string>
#include <string_view>

#include <Windows.h>

namespace modfw {
/**
 * @brief 将 UTF-16 宽字符串严格转换为 UTF-8。
 * @param[in] value 待转换的 UTF-16 文本视图；函数不保存该视图。
 * @return 转换后的 UTF-8 字符串。
 * @retval std::string{} 输入为空、长度超过 Win32 `int` 上限、包含非法 UTF-16，
 *         或 `WideCharToMultiByte` 未完整写入时返回空字符串。
 */
[[nodiscard]] inline auto to_utf8(const std::wstring_view value) -> std::string {
    if (value.empty()) {
        return {};
    }
    if (value.size() > static_cast<std::size_t>((std::numeric_limits<int>::max)())) {
        return {};
    }

    const auto sourceSize = static_cast<int>(value.size());
    const auto required = WideCharToMultiByte(CP_UTF8, WC_ERR_INVALID_CHARS, value.data(),
                                              sourceSize, nullptr, 0, nullptr, nullptr);
    if (required <= 0) {
        return {};
    }

    std::string result(static_cast<std::size_t>(required), '\0');
    const auto written = WideCharToMultiByte(CP_UTF8, WC_ERR_INVALID_CHARS, value.data(),
                                             sourceSize, result.data(), required, nullptr, nullptr);
    if (written != required) {
        return {};
    }
    return result;
}

}  // namespace modfw
