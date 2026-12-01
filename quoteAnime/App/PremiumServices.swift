import Foundation

/// Everything premium, built once. The composition root and `PremiumGate.shared` both read
/// `PremiumServices.live`, so the gate and the paywall share one entitlement source.
struct PremiumServices {
    let gate: PremiumGate
    let store: PremiumStore
    /// The "(solo pruebas)" switch. `nil` in a release build, where it must not exist.
    let testControls: TestPremiumControlling?

    static let live = make()

    static func make(
        paymentsEnabled: Bool = PremiumConfig.paymentsEnabled,
        client: RevenueCatClient? = nil,
        defaults: UserDefaults = .standard
    ) -> PremiumServices {
        let billing = RevenueCatPremium(
            client: client ?? RevenueCatSDKClient(
                paymentsEnabled: paymentsEnabled,
                apiKey: PremiumConfig.revenueCatAPIKey
            ),
            defaults: defaults
        )
        #if DEBUG
        let source = DebugPremiumOverrideSource(wrapping: billing, defaults: defaults)
        let testControls: TestPremiumControlling? = source
        #else
        let source = billing
        let testControls: TestPremiumControlling? = nil
        #endif
        return PremiumServices(
            gate: PremiumGate(source: source, paymentsEnabled: paymentsEnabled),
            store: billing,
            testControls: testControls
        )
    }
}
