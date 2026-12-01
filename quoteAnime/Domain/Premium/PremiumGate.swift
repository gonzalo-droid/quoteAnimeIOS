import Foundation
import Combine

/// Single place plan-based limits live, and the only type the rest of the app talks to about
/// premium. Where `isPremium` comes from is behind `PremiumEntitlementSource`: RevenueCat, wrapped
/// by a QA override in DEBUG builds.
///
/// `isPremium` proxies straight to the source rather than caching a copy, so there is no in-memory
/// state to go stale across the app's view models. What `ObservableObject` adds is the redraw: a
/// view that holds the gate as `@ObservedObject` re-renders when the entitlement changes.
final class PremiumGate: ObservableObject {
    static let shared = PremiumServices.live.gate
    static let freeHabitLimit = 3
    /// Missed days per calendar month and habit the streak protector forgives.
    static let protectedGapsPerMonth = 2

    /// Exposed for the paywall's DEBUG path only: a real purchase clears the QA override on
    /// *this* source (`DebugPremiumOverrideSource`).
    let source: PremiumEntitlementSource
    /// `PremiumConfig.paymentsEnabled` in the app. While `false` the free plan has no limits —
    /// there is no paywall to send anyone to — but `isPremium` stays the real entitlement, so ads
    /// keep following it. Defaults to `true` so tests exercise the paid plan unless they opt out.
    let paymentsEnabled: Bool
    private var cancellable: AnyCancellable?

    init(source: PremiumEntitlementSource, paymentsEnabled: Bool = true) {
        self.source = source
        self.paymentsEnabled = paymentsEnabled
        cancellable = source.isPremiumPublisher
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.objectWillChange.send() }
    }

    var isPremium: Bool { source.isPremium }

    /// For the view models that need to react rather than redraw.
    var isPremiumPublisher: AnyPublisher<Bool, Never> { source.isPremiumPublisher }

    var maxActiveHabits: Int {
        isPremium || !paymentsEnabled ? Int.max : Self.freeHabitLimit
    }

    /// Statistics and the streak protector stay hidden while nothing is for sale.
    var hasPremiumFeatures: Bool { isPremium && paymentsEnabled }

    var protectedGapsPerMonth: Int { hasPremiumFeatures ? Self.protectedGapsPerMonth : 0 }

    /// Called at launch and on every return to the foreground.
    func refresh() async {
        await source.refresh()
    }
}
