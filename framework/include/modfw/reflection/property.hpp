/**
 * @file property.hpp
 * @brief Inspect live Unreal metadata on the game thread without retaining engine handles.
 */
#pragma once

#include <cstdint>
#include <type_traits>

#include <Unreal/CoreUObject/UObject/Class.hpp>
#include <Unreal/CoreUObject/UObject/UnrealType.hpp>
#include <Unreal/UObject.hpp>
#include <Unreal/UnrealFlags.hpp>

namespace modfw {
/**
 * @brief 对 UObject 观察指针执行轻量有效性检查。
 * @param[in] obj 待检查的非拥有 UObject 指针。
 * @retval true 指针非空且仍能取得类元数据。
 * @retval false 指针为空或对象的类元数据已经失效。
 * @warning 本检查不能延长对象生命周期，也不能保证对象在后续帧仍然有效。
 */
[[nodiscard]] inline auto has_class(RC::Unreal::UObject* obj) -> bool {
    return obj != nullptr && obj->GetClassPrivate() != nullptr;
}

/**
 * @brief Compare the short name of a reflected struct.
 * @param[in] property Borrowed struct property, possibly null.
 * @param[in] name Expected engine name.
 * @return True for a matching name. Callers still validate size or full path when required.
 */
[[nodiscard]] inline auto has_struct_name(RC::Unreal::FStructProperty* property,
                                          const wchar_t* name) -> bool {
    const auto* type = property ? property->GetStruct().Get() : nullptr;
    return type && name && type->GetName() == name;
}

/**
 * @brief Check the container shape supported by the heap array helper.
 * @param[in] property Borrowed array property.
 * @return True for an ordinary array with a single inner element slot.
 * @note The caller must also check inner type, element size, direction and count limits.
 */
[[nodiscard]] inline auto is_heap_array(RC::Unreal::FArrayProperty* property) -> bool {
    using namespace RC::Unreal;
    return property && property->GetArrayDim() == 1 &&
           property->GetArrayFlags() == EArrayPropertyFlags::None &&
           property->GetElementSize() == sizeof(FScriptArray) && property->GetInner() &&
           property->GetInner()->GetArrayDim() == 1;
}

/**
 * @brief Match the concrete integer property type including its signedness and width.
 * @tparam T Expected fixed-width integer.
 * @param[in] property Borrowed numeric property or enum underlying property.
 * @return False for null, arrays, inconsistent sizes or unsupported types.
 */
template <typename T>
[[nodiscard]] inline auto matches_integral_property(RC::Unreal::FProperty* property) -> bool {
    using namespace RC::Unreal;
    if (!property || property->GetArrayDim() != 1 || property->GetElementSize() != sizeof(T)) {
        return false;
    }
    using Value = std::remove_cv_t<T>;
    if constexpr (std::is_same_v<Value, std::int8_t>) {
        return CastField<FInt8Property>(property) != nullptr;
    } else if constexpr (std::is_same_v<Value, std::uint8_t>) {
        return CastField<FByteProperty>(property) != nullptr;
    } else if constexpr (std::is_same_v<Value, std::int16_t>) {
        return CastField<FInt16Property>(property) != nullptr;
    } else if constexpr (std::is_same_v<Value, std::uint16_t>) {
        return CastField<FUInt16Property>(property) != nullptr;
    } else if constexpr (std::is_same_v<Value, std::int32_t>) {
        return CastField<FIntProperty>(property) != nullptr;
    } else if constexpr (std::is_same_v<Value, std::uint32_t>) {
        return CastField<FUInt32Property>(property) != nullptr;
    } else if constexpr (std::is_same_v<Value, std::int64_t>) {
        return CastField<FInt64Property>(property) != nullptr;
    } else if constexpr (std::is_same_v<Value, std::uint64_t>) {
        return CastField<FUInt64Property>(property) != nullptr;
    } else {
        return false;
    }
}
}  // namespace modfw
