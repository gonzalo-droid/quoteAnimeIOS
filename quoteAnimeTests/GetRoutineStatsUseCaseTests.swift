import Foundation
import Testing
@testable import quoteAnime

/// Android's `GetRoutineStatsUseCaseTest`, case by case. Today is Wednesday 2026-07-22.
@Suite("GetRoutineStatsUseCase")
@MainActor
struct GetRoutineStatsUseCaseTests {
    private let repository = FakeHabitRepository(calendar: TestCalendar.fixed)

    private func given(_ habits: (id: String, start: String, end: String?, dates: [String])...) {
        repository.seed(habits: habits.map {
            HabitFixture.make(
                id: $0.id, startDate: TestCalendar.date($0.start), endDate: $0.end.map(TestCalendar.date)
            )
        })
        habits.forEach { repository.seedCompletions(habitId: $0.id, dates: $0.dates.map(TestCalendar.date)) }
    }

    private func stats(_ period: StatsPeriod, today: String = "2026-07-22") async throws -> RoutineStats {
        try await GetRoutineStatsUseCase(repository: repository, calendar: TestCalendar.fixed)
            .execute(period: period, today: TestCalendar.date(today))
    }

    @Test("la semana va del lunes a hoy y se compara con los mismos días de la anterior")
    func week() async throws {
        // Previous week: Mon-Wed has 1 of 3; its Friday must not count.
        given(("a", "2026-01-01", nil, ["2026-07-20", "2026-07-21", "2026-07-13", "2026-07-17"]))

        let week = try await stats(.week)
        #expect(week == RoutineStats(completed: 2, expected: 3, bestStreak: 2, previousPercent: 33))
        #expect(week.percent == 66)
    }

    @Test("el domingo todavía es de la semana que empezó el lunes", arguments: [("2026-07-20", 1), ("2026-07-26", 7)])
    func weekEdges(today: String, expected: Int) async throws {
        given(("a", "2026-01-01", nil, []))

        #expect(try await stats(.week, today: today).expected == expected)
    }

    @Test("no se esperan los días de antes de empezar ni de después de terminar")
    func habitWindow() async throws {
        given(
            ("new", "2026-07-21", nil, ["2026-07-22"]),
            ("ended", "2026-07-01", "2026-07-20", ["2026-07-20"])
        )

        let week = try await stats(.week)
        #expect(week.completed == 2)
        #expect(week.expected == 3)
    }

    @Test("sin hábitos, o sin ninguno empezado, es cero y nada que comparar")
    func empty() async throws {
        #expect(try await stats(.month) == RoutineStats(completed: 0, expected: 0, bestStreak: 0, previousPercent: nil))

        given(("future", "2026-08-01", nil, []))
        let month = try await stats(.month)
        #expect(month.percent == 0)
        #expect(month.expected == 0)
    }

    @Test("el mes y el año empiezan en su primer día")
    func monthAndYear() async throws {
        given(("a", "2026-01-01", nil, ["2026-06-30", "2026-07-01"]))

        #expect(try await stats(.month).expected == 22)
        #expect(try await stats(.month).completed == 1)
        #expect(try await stats(.year).expected == 203)
        #expect(try await stats(.year).bestStreak == 2)
    }

    @Test("el mes anterior se recorta a su último día")
    func previousMonthIsClamped() async throws {
        // 31 March compares with the 28 days of February, 7 of them done.
        given(("a", "2026-01-01", nil, (1...7).map { "2026-02-0\($0)" }))

        #expect(try await stats(.month, today: "2026-03-31").previousPercent == 25)
    }

    @Test("un hábito archivado no cuenta")
    func archivedIsLeftOut() async throws {
        repository.seed(habits: [HabitFixture.make(id: "a", startDate: TestCalendar.date("2026-01-01"))], archived: ["a"])

        #expect(try await stats(.week).expected == 0)
    }

    @Test("cambiar de período recarga con el período elegido")
    func viewModelLoadsTheSelectedPeriod() async {
        given(("a", "2026-01-01", nil, []))
        let viewModel = StatsViewModel(
            getRoutineStats: GetRoutineStatsUseCase(repository: repository, calendar: TestCalendar.fixed),
            clock: { TestCalendar.date("2026-07-22") }
        )
        #expect(viewModel.uiState.stats == nil)

        await viewModel.load()
        #expect(viewModel.uiState.stats?.expected == 3)

        viewModel.uiState.period = .month
        await viewModel.load()
        #expect(viewModel.uiState.stats?.expected == 22)
    }
}
