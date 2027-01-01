import Foundation

/// A throwaway `UserDefaults` suite, so a test never reads or writes the real user's flags.
nonisolated struct TestDefaults {
    let defaults: UserDefaults
    private let suiteName = "test.premium.\(UUID().uuidString)"

    init() {
        defaults = UserDefaults(suiteName: suiteName)!
    }

    func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
    }
}
