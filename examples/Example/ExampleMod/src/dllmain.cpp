#include <Mod/CppUserModBase.hpp>

namespace {
class ExampleMod final : public RC::CppUserModBase {
public:
    ExampleMod() {
        ModName = STR("ExampleMod");
        ModVersion = STR("") MODFW_VERSION;
    }
};
}  // namespace

extern "C" __declspec(dllexport) auto start_mod() noexcept -> RC::CppUserModBase* {
    try {
        return new ExampleMod{};
    } catch (...) {
        return nullptr;
    }
}

extern "C" __declspec(dllexport) auto uninstall_mod(RC::CppUserModBase* mod) noexcept -> void {
    delete mod;
}
