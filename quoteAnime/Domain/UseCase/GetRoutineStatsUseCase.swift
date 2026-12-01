import Foundation

/// Active habits only: an archived one doesn't store when it stopped being expected. Mirrors
/// Android's `GetRoutineStatsUseCase`.
struct GetRoutineStatsUseCase {
    private let repository: HabitRepository
    private let calculateStreak: CalculateStreakUseCase
    private let calendar: Calendar

    init(repository: HabitRepository, calendar: Calendar = .current) {
        self.repository = repository
        self.calculateStreak = CalculateStreakUseCase(calendar: calendar)
        self.calendar = calendar
    }

    func execute(period: StatsPeriod, today: Date = Date()) async throws -> RoutineStats {
        var history: [(habit: Habit, dates: [Date])] = []
        for habit in try await repository.fetchActiveHabits() {
            history.append((habit, try await repository.fetchCompletions(habitId: habit.id)))
        }

        let end = calendar.startOfDay(for: today)
        let start = start(of: period, containing: end)
        let previousStart = previous(start, period)
        let previousEnd = previous(end, period)

        let done = completed(history, from: start, to: end)
        let previousExpected = expected(history, from: previousStart, to: previousEnd)
        return RoutineStats(
            completed: done.count,
            expected: expected(history, from: start, to: end),
            bestStreak: calculateStreak.execute(dates: done, today: end).best,
            previousPercent: previousExpected == 0 ? nil : RoutineStats.percent(
                completed(history, from: previousStart, to: previousEnd).count, of: previousExpected
            )
        )
    }

    private func start(of period: StatsPeriod, containing day: Date) -> Date {
        switch period {
        case .week:
            // Monday, whatever the user's locale starts the week on.
            let daysSinceMonday = (calendar.component(.weekday, from: day) + 5) % 7
            return calendar.date(byAdding: .day, value: -daysSinceMonday, to: day) ?? day
        case .month:
            return calendar.dateInterval(of: .month, for: day)?.start ?? day
        case .year:
            return calendar.dateInterval(of: .year, for: day)?.start ?? day
        }
    }

    /// The same day one period earlier; a day the previous month doesn't have becomes its last one.
    private func previous(_ day: Date, _ period: StatsPeriod) -> Date {
        let unit: Calendar.Component
        switch period {
        case .week: unit = .weekOfYear
        case .month: unit = .month
        case .year: unit = .year
        }
        return calendar.date(byAdding: unit, value: -1, to: day).map(calendar.startOfDay(for:)) ?? day
    }

    private func completed(_ history: [(habit: Habit, dates: [Date])], from start: Date, to end: Date) -> [Date] {
        history.flatMap { habit, dates in
            Set(dates.map(calendar.startOfDay(for:)))
                .filter { $0 >= start && $0 <= end && habit.isActiveOn($0, calendar: calendar) }
        }
    }

    private func expected(_ history: [(habit: Habit, dates: [Date])], from start: Date, to end: Date) -> Int {
        history.reduce(0) { total, entry in
            let from = max(start, calendar.startOfDay(for: entry.habit.startDate))
            let to = entry.habit.endDate.map { min(end, calendar.startOfDay(for: $0)) } ?? end
            return total + max(0, calendar.days(from: from, to: to) + 1)
        }
    }
}
