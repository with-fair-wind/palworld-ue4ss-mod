/**
 * @file pin_module.hpp
 * @brief Keep UE4SS callback code mapped until process exit on Windows.
 */
#pragma once

#include <Windows.h>

namespace modfw {
/**
 * @brief 保持本 DLL 代码页存活到进程退出，覆盖 UE4SS 延迟回收失效回调闭包的窗口。
 * @details UE4SS 的全局回调注销会等待在途执行，但无效闭包由独立 GC 线程稍后销毁；
 *          CppMod 随后立即 FreeLibrary。固定模块不保留 mod 实例或 Hook，只防止闭包析构代码失效。
 * @return true if Windows pinned the containing module.
 */
[[nodiscard]] inline auto pin_current_module() noexcept -> bool {
    HMODULE module{};
    return GetModuleHandleExW(
               GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS | GET_MODULE_HANDLE_EX_FLAG_PIN,
               reinterpret_cast<LPCWSTR>(&pin_current_module), &module) != FALSE;
}

}  // namespace modfw
