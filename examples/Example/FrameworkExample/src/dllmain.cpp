/** @file dllmain.cpp
 * @brief One read-only check at initialization. No idle polling, hooks or retained objects.
 */
#include <DynamicOutput/DynamicOutput.hpp>
#include <Mod/CppUserModBase.hpp>
#include <Unreal/UObjectGlobals.hpp>
#include <Unreal/UnrealInitializer.hpp>
#include <modfw/reflection/property.hpp>
#include <probe.hpp>

namespace {
class FrameworkExample final : public RC::CppUserModBase {
public:
    FrameworkExample() {
        ModName = STR("FrameworkExample");
        ModVersion = STR("") MODFW_VERSION;
    }

    auto on_unreal_init() noexcept -> void override {
        using namespace RC::Unreal;
        try {
            auto result = probe::Result::Skipped;
            if (IsInGameThreadRaw()) {
                auto* object = UObjectGlobals::StaticFindObject<UObject*>(
                    nullptr, nullptr, STR("/Script/CoreUObject.Object"));
                result = modfw::has_class(object) ? probe::Result::Ready : probe::Result::Missing;
            }
            RC::Output::send<RC::LogLevel::Verbose>(STR("FrameworkExample: {}\n"),
                                                    describe(result));
        } catch (...) {
            // The optional diagnostic must not interrupt UE4SS initialization.
        }
    }
};
}  // namespace

extern "C" __declspec(dllexport) auto start_mod() noexcept -> RC::CppUserModBase* {
    try {
        return new FrameworkExample{};
    } catch (...) {
        return nullptr;
    }
}

extern "C" __declspec(dllexport) auto uninstall_mod(RC::CppUserModBase* mod) noexcept -> void {
    delete mod;
}
