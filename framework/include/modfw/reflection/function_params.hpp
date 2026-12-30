/**
 * @file function_params.hpp
 * @brief Game-thread UFunction storage and reflected parameter checks.
 */
#pragma once

#include <cstddef>
#include <stdexcept>
#include <vector>

#include <DynamicOutput/DynamicOutput.hpp>
#include <Unreal/CoreUObject/UObject/Class.hpp>
#include <Unreal/CoreUObject/UObject/UnrealType.hpp>
#include <Unreal/UnrealCoreStructs.hpp>
#include <modfw/core/parameter_direction.hpp>
#include <modfw/core/parameter_layout.hpp>

namespace modfw {
/**
 * @brief Own one aligned parameter frame and its engine-managed fields.
 * @note Borrow the function only for the current game-thread call. Validate the signature first.
 */
class FunctionParams final {
public:
    /**
     * @brief Initialize an empty or validated frame.
     * @param[in] function Live reflected function, or null for an empty frame.
     */
    explicit FunctionParams(RC::Unreal::UFunction* function) : function_{function} {
        if (!function_) {
            return;
        }
        const auto units =
            parameter_units(function_->GetParmsSize(), function_->GetPropertiesSize(),
                            function_->GetMinAlignment());
        if (!units) {
            throw std::runtime_error("Unsupported reflected parameter storage.");
        }
        if (*units != 0) {
            storage_.resize(*units);
            function_->InitializeStruct(data());
        }
    }

    FunctionParams(const FunctionParams&) = delete;
    auto operator=(const FunctionParams&) -> FunctionParams& = delete;
    FunctionParams(FunctionParams&&) = delete;
    auto operator=(FunctionParams&&) -> FunctionParams& = delete;

    /** @brief Release owned fields without allowing exceptions through the hook boundary. */
    ~FunctionParams() noexcept {
        if (storage_.empty()) {
            return;
        }
        try {
            function_->DestroyStruct(data());
        } catch (...) {
            try {
                RC::Output::send<RC::LogLevel::Error>(
                    STR("modfw: parameter destruction failed.\n"));
            } catch (...) {
                // The log sink may have shut down already.
            }
        }
    }

    /** @brief Access initialized storage.
     * @return Borrowed frame address valid until destruction, or null for an empty frame.
     */
    [[nodiscard]] auto data() noexcept -> void* {
        return storage_.empty() ? nullptr : storage_.data();
    }

private:
    RC::Unreal::UFunction* function_;
    std::vector<std::max_align_t> storage_;
};

/**
 * @brief Count and bound all CPF_Parm fields, including return and deprecated parameters.
 * @param[in] function Function resolved on the game thread.
 * @param[in] expected Required number of parameters.
 * @return True if the parameter list fits. Callers still check names, types and directions.
 */
[[nodiscard]] inline auto has_exact_parameter_count(RC::Unreal::UFunction* function,
                                                    const std::size_t expected) -> bool {
    using namespace RC::Unreal;
    if (!function || !parameter_units(function->GetParmsSize(), function->GetPropertiesSize(),
                                      function->GetMinAlignment())) {
        return false;
    }
    std::size_t count{};
    for (auto* property :
         TFieldRange<FProperty>(function, EFieldIterationFlags::IncludeDeprecated)) {
        if (!property->HasAnyPropertyFlags(CPF_Parm)) {
            continue;
        }
        if (++count > expected ||
            !parameter_fits(function->GetParmsSize(), property->GetOffset_Internal(),
                            property->GetElementSize(), property->GetArrayDim())) {
            return false;
        }
    }
    return count == expected;
}

/**
 * @brief 判断属性是否是输入参数。
 * @details 委托 @ref parameter_direction.hpp 的纯标志判定；`const T&` 同时带
 *          CPF_ConstParm/CPF_ReferenceParm/CPF_OutParm 时仍判为只读输入。
 * @param[in] property 运行时属性，可为空。
 * @return 仅当属性方向匹配时返回 true。
 */
[[nodiscard]] inline auto is_input_parameter(RC::Unreal::FProperty* property) -> bool {
    using namespace RC::Unreal;
    return property != nullptr &&
           modfw::is_input_direction(property->HasAnyPropertyFlags(CPF_Parm),
                                     property->HasAnyPropertyFlags(CPF_OutParm),
                                     property->HasAnyPropertyFlags(CPF_ConstParm),
                                     property->HasAnyPropertyFlags(CPF_ReturnParm));
}

/**
 * @brief 判断属性是否是非 const 非返回值输出参数。
 * @details `const T&`（同时带 CPF_ConstParm 与 CPF_OutParm）是只读输入，不得当作可写输出。
 * @param[in] property 运行时属性，可为空。
 * @return 仅当属性方向匹配时返回 true。
 */
[[nodiscard]] inline auto is_output_parameter(RC::Unreal::FProperty* property) -> bool {
    using namespace RC::Unreal;
    return property != nullptr &&
           modfw::is_output_direction(property->HasAnyPropertyFlags(CPF_Parm),
                                      property->HasAnyPropertyFlags(CPF_OutParm),
                                      property->HasAnyPropertyFlags(CPF_ConstParm),
                                      property->HasAnyPropertyFlags(CPF_ReturnParm));
}

/** @brief 判断属性是否是函数返回值。
 * @param[in] property 运行时属性，可为空。
 * @return 仅当参数具有返回标志时返回 true。
 */
[[nodiscard]] inline auto is_return_parameter(RC::Unreal::FProperty* property) -> bool {
    using namespace RC::Unreal;
    return property != nullptr &&
           modfw::is_return_direction(property->HasAnyPropertyFlags(CPF_Parm),
                                      property->HasAnyPropertyFlags(CPF_OutParm),
                                      property->HasAnyPropertyFlags(CPF_ConstParm),
                                      property->HasAnyPropertyFlags(CPF_ReturnParm));
}

}  // namespace modfw
