import Foundation
import WidgetKit

/// Decides whether the per-habit widgets draw a lock, and tells the extension through the App
/// Group. Android refuses to add one; iOS can't stop anyone from adding a widget.
///
/// Whoever already had one placed when the paid version first runs keeps theirs. That is recorded
/// once, here and only here: until then the extension finds no lock and draws the widget as usual,
/// so it doesn't matter whether the app or the widget runs first after the update.
@MainActor
final class HabitWidgetLock {
    /// Read by the extension (`WidgetSharedKey.habitWidgetLocked`).
    static let lockedKey = "habit_widget_locked"
    static let keptKey = "habit_widget_kept_from_free"

    private let premiumGate: PremiumGate
    private let defaults: UserDefaults?
    private let placedKinds: () async throws -> [String]
    private let reload: () -> Void

    init(
        premiumGate: PremiumGate,
        defaults: UserDefaults? = UserDefaults(suiteName: WidgetSharedKeys.suiteName),
        placedKinds: @escaping () async throws -> [String] = HabitWidgetLock.currentKinds,
        reload: @escaping () -> Void = { WidgetCenter.shared.reloadTimelines(ofKind: "HabitWidget") }
    ) {
        self.premiumGate = premiumGate
        self.defaults = defaults
        self.placedKinds = placedKinds
        self.reload = reload
        // No habit snapshot means a fresh install: there is nothing to keep. Decided before
        // anything can write one, so a widget added before the first launch doesn't count.
        if premiumGate.paymentsEnabled, kept == nil, defaults?.data(forKey: HabitWidgetSharedKeys.snapshot) == nil {
            defaults?.set(false, forKey: Self.keptKey)
        }
    }

    func update() async {
        if premiumGate.paymentsEnabled, kept == nil, let kinds = try? await placedKinds() {
            defaults?.set(kinds.contains("HabitWidget"), forKey: Self.keptKey)
        }
        // Still unknown (WidgetCenter failed): nothing is locked and the next launch asks again.
        let locked = premiumGate.paymentsEnabled && !premiumGate.isPremium && kept == false
        guard let defaults, locked != defaults.bool(forKey: Self.lockedKey) else { return }
        defaults.set(locked, forKey: Self.lockedKey)
        reload()
    }

    private var kept: Bool? { defaults?.object(forKey: Self.keptKey) as? Bool }

    nonisolated private static func currentKinds() async throws -> [String] {
        try await withCheckedThrowingContinuation { continuation in
            WidgetCenter.shared.getCurrentConfigurations { @Sendable result in
                continuation.resume(with: result.map { $0.map(\.kind) })
            }
        }
    }
}
