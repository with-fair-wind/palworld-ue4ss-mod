/**
 * @file frame_budget.hpp
 * @brief Monotonic time limit for one slice of game-thread work.
 */
#pragma once

#include <chrono>

namespace modfw {
/**
 * @brief Measure one batch, leaving item limits, scheduling and retries to the caller.
 * @note Check after each expensive call. A soft limit cannot interrupt work in progress.
 */
class FrameBudget final {
public:
    using Clock = std::chrono::steady_clock;

    /**
     * @brief Start a new time budget.
     * @param[in] limit Maximum elapsed time. A non-positive limit expires immediately.
     * @param[in] start Start time, defaulting to the current steady clock.
     */
    explicit FrameBudget(Clock::duration limit, Clock::time_point start = Clock::now()) noexcept
        : limit_{limit}, start_{start} {}

    /**
     * @brief Measure elapsed time without truncating to a coarser unit.
     * @param[in] now Time of observation.
     * @return Duration since this batch began.
     */
    [[nodiscard]] auto elapsed(Clock::time_point now = Clock::now()) const noexcept
        -> Clock::duration {
        return now - start_;
    }

    /**
     * @brief Check the inclusive stop boundary.
     * @param[in] now Time of observation.
     * @return True once elapsed time reaches the limit.
     */
    [[nodiscard]] auto expired(Clock::time_point now = Clock::now()) const noexcept -> bool {
        return elapsed(now) >= limit_;
    }

private:
    Clock::duration limit_;
    Clock::time_point start_;
};
}  // namespace modfw
