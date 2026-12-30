/** @file rules.cpp
 * @brief Keep unavailable metadata distinct from a skipped probe.
 */
#include <string_view>

#include <probe.hpp>

int main() {
    using probe::Result;
    using namespace std::literals;
    static_assert(describe(Result::Ready) == L"Object class available"sv);
    static_assert(describe(Result::Missing) == L"Object class unavailable"sv);
    static_assert(describe(Result::Skipped) == L"Skipped outside the game thread"sv);
    return 0;
}
