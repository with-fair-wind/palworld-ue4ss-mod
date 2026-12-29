/**
 * @file player_state_gate_tests.cpp
 * @brief Missing and blocked states must both fail closed.
 */
#include <optional>

#include <common/player_state_gate.hpp>

int main() {
    return pal_game::state_gate_allows(std::nullopt) ||
           pal_game::state_gate_allows(std::optional<bool>{true}) ||
           !pal_game::state_gate_allows(std::optional<bool>{false});
}
