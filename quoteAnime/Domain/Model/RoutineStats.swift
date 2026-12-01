import Foundation

enum StatsPeriod: CaseIterable {
    case week, month, year
}

struct RoutineStats: Equatable {
    /// Habit-days completed and possible in the period, up to today.
    let completed: Int
    let expected: Int
    /// Longest run of days with at least one habit completed, inside the period.
    let bestStreak: Int
    /// Same stretch of the previous period; `nil` when no habit existed then.
    let previousPercent: Int?

    var percent: Int { Self.percent(completed, of: expected) }

    static func percent(_ completed: Int, of expected: Int) -> Int {
        expected == 0 ? 0 : completed * 100 / expected
    }
}
