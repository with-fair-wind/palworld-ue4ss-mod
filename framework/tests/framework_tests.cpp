/**
 * @file framework_tests.cpp
 * @brief 参数方向纯标志判定测试：覆盖 CPF_Parm/OutParm/ConstParm/ReturnParm 全部 16 种组合。
 */
#include <chrono>
#include <iostream>

#include <modfw/core/frame_budget.hpp>
#include <modfw/core/parameter_direction.hpp>
#include <modfw/core/parameter_layout.hpp>
#ifdef _WIN32
#include <modfw/text/utf8.hpp>
#endif
namespace {
int failures = 0;

void check(const bool condition, const char* expression, const int line) {
    if (!condition) {
        std::cerr << "FAIL line " << line << ": " << expression << '\n';
        ++failures;
    }
}
}  // namespace

#define CHECK(expression) check((expression), #expression, __LINE__)

void test_all_flag_combinations() {
    for (int flags = 0; flags < 16; ++flags) {
        const bool parm = (flags & 1) != 0;
        const bool outParm = (flags & 2) != 0;
        const bool constParm = (flags & 4) != 0;
        const bool returnParm = (flags & 8) != 0;
        const auto expectedInput = parm && !returnParm && (!outParm || constParm);
        const auto expectedOutput = parm && !returnParm && outParm && !constParm;
        const auto expectedReturn = parm && returnParm;
        if (modfw::is_input_direction(parm, outParm, constParm, returnParm) != expectedInput) {
            std::cerr << "FAIL flags=" << flags << ": input mismatch\n";
            ++failures;
        }
        if (modfw::is_output_direction(parm, outParm, constParm, returnParm) != expectedOutput) {
            std::cerr << "FAIL flags=" << flags << ": output mismatch\n";
            ++failures;
        }
        if (modfw::is_return_direction(parm, outParm, constParm, returnParm) != expectedReturn) {
            std::cerr << "FAIL flags=" << flags << ": return mismatch\n";
            ++failures;
        }
        // 输入与可写输出必须互斥；const T&（parm+out+const）只能判为输入。
        if (expectedInput && expectedOutput) {
            std::cerr << "FAIL flags=" << flags << ": input and output both true\n";
            ++failures;
        }
    }
}

void test_const_reference_is_input_only() {
    // const T&：CPF_Parm | CPF_OutParm | CPF_ConstParm，无 ReturnParm。
    CHECK(modfw::is_input_direction(true, true, true, false));
    CHECK(!modfw::is_output_direction(true, true, true, false));
    CHECK(!modfw::is_return_direction(true, true, true, false));
}

void test_plain_output_is_writable() {
    // T& 输出：CPF_Parm | CPF_OutParm，无 ConstParm。
    CHECK(!modfw::is_input_direction(true, true, false, false));
    CHECK(modfw::is_output_direction(true, true, false, false));
    CHECK(!modfw::is_return_direction(true, true, false, false));
}

void test_return_value_is_never_input_or_output() {
    CHECK(!modfw::is_input_direction(true, false, false, true));
    CHECK(!modfw::is_output_direction(true, false, false, true));
    CHECK(modfw::is_return_direction(true, false, false, true));
}

void test_parameter_layout() {
    using modfw::parameter_fits;
    using modfw::parameter_units;
    constexpr auto kUnit = static_cast<int>(sizeof(std::max_align_t));
    CHECK(parameter_units(0, 0, 1) == 0);
    CHECK(parameter_units(1, kUnit + 1, alignof(std::max_align_t)) == 2);
    CHECK(parameter_units(kUnit + 1, 1, 1) == 2);
    CHECK(!parameter_units(-1, 1, 1));
    CHECK(!parameter_units(1, -1, 1));
    CHECK(!parameter_units(1, 1024 * 1024 + 1, 1));
    CHECK(!parameter_units(1, 1, 0));
    CHECK(!parameter_units(1, 1, 3));
    CHECK(!parameter_units(1, 1, 2 * alignof(std::max_align_t)));
    CHECK(parameter_fits(8, 4, 4, 1));
    CHECK(!parameter_fits(8, 4, 5, 1));
    CHECK(!parameter_fits(8, 4, 4, 2));
    CHECK(!parameter_fits(8, -1, 4, 1));
    CHECK(!parameter_fits(8, 4, 0, 1));
    CHECK(!parameter_fits(8, 4, INT32_MAX, 1));
}

void test_utf8() {
#ifdef _WIN32
    CHECK(modfw::to_utf8(L"").empty());
    CHECK(modfw::to_utf8(L"ID") == "ID");
    CHECK(modfw::to_utf8(L"\u7269\U0001F409") == "\xE7\x89\xA9\xF0\x9F\x90\x89");
    CHECK(modfw::to_utf8(std::wstring_view{L"a\0b", 3}) == std::string("a\0b", 3));
    CHECK(modfw::to_utf8(std::wstring(1, static_cast<wchar_t>(0xD800))).empty());
#endif
}

void test_frame_budget() {
    using namespace std::chrono_literals;
    const modfw::FrameBudget::Clock::time_point start{};
    const modfw::FrameBudget frame{500us, start};
    CHECK(frame.elapsed(start + 150us) == 150us);
    CHECK(!frame.expired(start + 499us));
    CHECK(frame.expired(start + 500us));
    CHECK(frame.expired(start + 2ms));
    CHECK((modfw::FrameBudget{0us, start}.expired(start)));
}

int main() {
    test_frame_budget();
    test_parameter_layout();
    test_all_flag_combinations();
    test_const_reference_is_input_only();
    test_plain_output_is_writable();
    test_return_value_is_never_input_or_output();
    test_utf8();
    if (failures != 0) {
        std::cerr << failures << " failure(s)\n";
        return 1;
    }
    return 0;
}
