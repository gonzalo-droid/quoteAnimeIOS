import Foundation
import Combine

/// `stats` is nil while loading.
struct StatsUiState {
    var period: StatsPeriod = .week
    var stats: RoutineStats?
}

@MainActor
final class StatsViewModel: ObservableObject {
    @Published var uiState = StatsUiState()

    private let getRoutineStats: GetRoutineStatsUseCase
    private let clock: () -> Date

    init(getRoutineStats: GetRoutineStatsUseCase, clock: @escaping () -> Date = Date.init) {
        self.getRoutineStats = getRoutineStats
        self.clock = clock
    }

    func load() async {
        let period = uiState.period
        do {
            let stats = try await getRoutineStats.execute(period: period, today: clock())
            // Another period was picked meanwhile: its own load is the one that counts.
            guard period == uiState.period else { return }
            uiState.stats = stats
        } catch {
            print("[StatsViewModel] load error: \(error)")
            guard period == uiState.period else { return }
            uiState.stats = RoutineStats(completed: 0, expected: 0, bestStreak: 0, previousPercent: nil)
        }
    }
}
