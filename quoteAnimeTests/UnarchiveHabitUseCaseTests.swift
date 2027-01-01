import Foundation
import Testing
@testable import quoteAnime

@Suite("UnarchiveHabitUseCase")
@MainActor
struct UnarchiveHabitUseCaseTests {

    private func repository(active: Int) -> FakeHabitRepository {
        let repository = FakeHabitRepository()
        repository.seed(
            habits: HabitFixture.makeMany(active) + [HabitFixture.make(id: "archived")], archived: ["archived"]
        )
        return repository
    }

    @Test("el límite gratuito también vale al restaurar")
    func limitApplies() async throws {
        let repository = repository(active: 3)

        await #expect(throws: UnarchiveHabitError.habitLimitReached) {
            try await UnarchiveHabitUseCase(repository: repository, premiumGate: .fake()).execute(id: "archived")
        }
        #expect(repository.archivedIds == ["archived"])
    }

    @Test("con Premium, con los pagos apagados o con lugar libre se restaura", arguments: [
        (3, true, true), (3, false, false), (2, false, true),
    ])
    func restores(active: Int, premium: Bool, payments: Bool) async throws {
        let repository = repository(active: active)
        let gate = PremiumGate(source: FakeEntitlementSource(isPremium: premium), paymentsEnabled: payments)

        try await UnarchiveHabitUseCase(repository: repository, premiumGate: gate).execute(id: "archived")

        #expect(repository.archivedIds.isEmpty)
    }

    private func routine(
        _ repository: FakeHabitRepository,
        gate: PremiumGate,
        scheduler: FakeHabitReminderScheduler = FakeHabitReminderScheduler()
    ) -> RoutineViewModel {
        RoutineViewModel(
            getActiveHabitsUseCase: GetActiveHabitsUseCase(
                repository: repository, protectedGaps: { gate.protectedGapsPerMonth }
            ),
            getArchivedHabitsUseCase: GetArchivedHabitsUseCase(repository: repository),
            getGlobalStreakUseCase: GetGlobalStreakUseCase(repository: repository),
            toggleHabitCompletionUseCase: ToggleHabitCompletionUseCase(repository: repository),
            archiveHabitUseCase: ArchiveHabitUseCase(repository: repository),
            unarchiveHabitUseCase: UnarchiveHabitUseCase(repository: repository, premiumGate: gate),
            deleteHabitUseCase: DeleteHabitUseCase(repository: repository),
            habitReminderScheduler: scheduler,
            routineWidgetRefresher: FakeRoutineWidgetRefresher(),
            premiumGate: gate
        )
    }

    @Test("restaurar desde la lista vuelve a programar el recordatorio, salvo que el límite lo impida", arguments: [
        (2, ["archived"]), (3, []),
    ])
    func restoringReschedulesTheReminder(active: Int, scheduled: [String]) async {
        let scheduler = FakeHabitReminderScheduler()
        let viewModel = routine(repository(active: active), gate: .fake(), scheduler: scheduler)
        viewModel.onFilterChanged(.archived)
        for _ in 0..<200 { await Task.yield() }

        viewModel.onUnarchive("archived")
        for _ in 0..<200 { await Task.yield() }

        #expect(scheduler.scheduledHabitIds == scheduled)
    }

    @Test("Mi Rutina avisa cuando no puede restaurar")
    func routineShowsTheMessage() async {
        let repository = repository(active: 3)
        let viewModel = routine(repository, gate: .fake())

        viewModel.onUnarchive("archived")
        for _ in 0..<200 { await Task.yield() }

        #expect(viewModel.uiState.isShowingLimitMessage)
        #expect(repository.archivedIds == ["archived"])
    }

    @Test("el botón de estadísticas se ve sólo con pagos y abre el paywall sin Premium", arguments: [
        (false, true, false, false), (true, false, true, false), (true, true, true, true),
    ])
    func statsEntry(payments: Bool, premium: Bool, shows: Bool, opens: Bool) {
        let gate = PremiumGate(source: FakeEntitlementSource(isPremium: premium), paymentsEnabled: payments)
        let viewModel = routine(repository(active: 0), gate: gate)

        #expect(viewModel.uiState.showStats == shows)
        #expect(viewModel.uiState.canOpenStats == opens)
    }
}
