import Foundation

enum UnarchiveHabitError: Error, Equatable {
    /// The plan's limit of active habits is reached; nothing was restored.
    case habitLimitReached
}

struct UnarchiveHabitUseCase {
    private let repository: HabitRepository
    private let premiumGate: PremiumGate

    init(repository: HabitRepository, premiumGate: PremiumGate) {
        self.repository = repository
        self.premiumGate = premiumGate
    }

    func execute(id: String) async throws {
        guard try await repository.countActiveHabits() < premiumGate.maxActiveHabits else {
            throw UnarchiveHabitError.habitLimitReached
        }
        try await repository.unarchiveHabit(id: id)
    }
}
