/**
 * @file text_encoding.hpp
 * @brief Palworld raw ID conversion and the common UTF-8 boundary.
 */
#pragma once

#include <string>
#include <string_view>

#include <modfw/text/utf8.hpp>

namespace text_encoding {
using modfw::to_utf8;

/**
 * @brief 将 ASCII Raw ID 的每个字节扩展为宽字符。
 * @param[in] value 待扩展的 ASCII 标识符视图；函数不保存该视图。
 * @return 由输入字节逐一扩展得到的宽字符串。
 * @details 本函数仅适用于 ASCII 标识符，不是通用的 UTF-8 转 UTF-16 接口。
 */
[[nodiscard]] inline auto widen_ascii(const std::string_view value) -> std::wstring {
    std::wstring result;
    result.reserve(value.size());
    for (const auto character : value) {
        result.push_back(static_cast<wchar_t>(static_cast<unsigned char>(character)));
    }
    return result;
}
}  // namespace text_encoding
