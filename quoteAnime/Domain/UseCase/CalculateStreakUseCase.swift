import Foundation

/// Pure function: given the dates a habit was completed, returns the streak state. A
/// streak stays alive while the most recent completion is today or yesterday. Mirrors the
/// Android use case of the same name exactly.
///
/// The streak protector bridges up to `protectedGapsPerMonth` single missed days per calendar
/// month. A bridged day keeps the streak but doesn't add to it; two missed days in a row break it.
struct CalculateStreakUseCase {
    private let calendar: Calendar

    /// The calendar is injectable so tests can pin a timezone. Android takes `LocalDate`,
    /// which has no timezone at all, so on iOS the calendar is what decides which day an
    /// instant belongs to — that makes it worth being explicit about in tests.
    init(calendar: Calendar = .current) {
        self.calendar = calendar
    }

    func execute(dates: [Date], today: Date, protectedGapsPerMonth: Int = 0) -> StreakState {
        let days = Set(dates.map { calendar.startOfDay(for: $0) }).sorted()
        guard let last = days.last else { return StreakState() }

        var usedGaps: [DateComponents: Int] = [:]
        /// `next` is two days after the last completion; the missed day is the one before it.
        func protectsDay(before next: Date) -> Bool {
            guard let missed = calendar.date(byAdding: .day, value: -1, to: next) else { return false }
            let month = calendar.dateComponents([.year, .month], from: missed)
            guard usedGaps[month, default: 0] < protectedGapsPerMonth else { return false }
            usedGaps[month, default: 0] += 1
            return true
        }
        func continues(from previous: Date, to next: Date) -> Bool {
            switch calendar.days(from: previous, to: next) {
            case 0, 1: return true
            case 2: return protectsDay(before: next)
            default: return false
            }
        }

        var run = 1
        var best = 1
        for (previous, next) in zip(days, days.dropFirst()) {
            run = continues(from: previous, to: next) ? run + 1 : 1
            best = max(best, run)
        }

        let todayStart = calendar.startOfDay(for: today)
        return StreakState(
            current: continues(from: last, to: todayStart) ? run : 0,
            best: best,
            lastCompletedDate: last,
            completedToday: last == todayStart
        )
    }
}

extension Calendar {
    /// Android's `ChronoUnit.DAYS.between`. Counted from noon to noon: where the clock changes at
    /// midnight, two consecutive starts of day can be 23 hours apart, which is zero whole days.
    func days(from start: Date, to end: Date) -> Int {
        func noon(_ day: Date) -> Date { date(bySettingHour: 12, minute: 0, second: 0, of: day) ?? day }
        return dateComponents([.day], from: noon(start), to: noon(end)).day ?? 0
    }
}
