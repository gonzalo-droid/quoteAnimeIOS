#if DEBUG
import Foundation
import Combine

/// QA override compiled **only into DEBUG builds**: a release binary has exactly one possible
/// answer to "is this user premium", RevenueCat's.
///
/// With no override set everything behaves as in production. An override pins the answer until it
/// is cleared, and a real purchase clears it.
final class DebugPremiumOverrideSource: PremiumEntitlementSource {
    /// The pre-billing flag's own key, reused on purpose so QA state set by the old mock still
    /// means something. Presence, not the value, is what marks an override as set.
    private static let overrideKey = "pref_is_premium"

    private let wrapped: PremiumEntitlementSource
    private let defaults: UserDefaults
    private let subject: CurrentValueSubject<Bool, Never>
    private var cancellable: AnyCancellable?

    init(wrapping wrapped: PremiumEntitlementSource, defaults: UserDefaults = .standard) {
        self.wrapped = wrapped
        self.defaults = defaults
        self.subject = CurrentValueSubject(
            Self.readOverride(defaults) ?? wrapped.isPremium
        )
        cancellable = wrapped.isPremiumPublisher.sink { [weak self] _ in
            self?.recompute()
        }
    }

    // MARK: - PremiumEntitlementSource

    var isPremium: Bool { subject.value }

    var isPremiumPublisher: AnyPublisher<Bool, Never> { subject.eraseToAnyPublisher() }

    func refresh() async {
        await wrapped.refresh()
        recompute()
    }

    // MARK: - QA controls

    /// `nil` means "follow the store".
    var override: Bool? {
        Self.readOverride(defaults)
    }

    func setOverride(_ value: Bool) {
        defaults.set(value, forKey: Self.overrideKey)
        recompute()
    }

    func clearOverride() {
        defaults.removeObject(forKey: Self.overrideKey)
        recompute()
    }

    // MARK: - Internals

    private static func readOverride(_ defaults: UserDefaults) -> Bool? {
        guard defaults.object(forKey: overrideKey) != nil else { return nil }
        return defaults.bool(forKey: overrideKey)
    }

    private func recompute() {
        let newValue = Self.readOverride(defaults) ?? wrapped.isPremium
        guard subject.value != newValue else { return }
        subject.send(newValue)
    }
}

extension DebugPremiumOverrideSource: TestPremiumControlling {
    func setTestPremium(_ enabled: Bool) {
        setOverride(enabled)
    }
}
#endif
