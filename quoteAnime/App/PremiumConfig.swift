import Foundation

enum PremiumConfig {
    /// `false`: the subscription is not offered anywhere. No paywall entry is shown, habits are
    /// unlimited, no widget is locked, statistics and the streak protector stay hidden, and
    /// RevenueCat is never configured. Ads follow the real entitlement and keep showing. Same
    /// switch as Android's `PremiumGate.PAYMENTS_ENABLED`.
    ///
    /// Before flipping this to `true`, all of these must be done:
    /// 1. **App Store Connect** — `premium_subscription` (monthly) and
    ///    `premium_subscription_annual` in one subscription group, ready to submit with the
    ///    version that ships the switch, and the Paid Apps agreement active.
    /// 2. **RevenueCat** — the iOS app, the entitlement `premium` and a current offering with both
    ///    products; its public SDK key in `RevenueCat.local.xcconfig` (see `RevenueCat.xcconfig`).
    /// 3. **App Privacy** in App Store Connect — purchase history, which RevenueCat collects.
    /// 4. **Sandbox test** on a real device: buy, cancel, restore on a second install, manage.
    /// 5. **Docs** — `PARITY.md`, `CLAUDE.md` and `CHANGELOG.md`.
    static let paymentsEnabled = false

    /// What the app uses: `paymentsEnabled`, or a Debug run launched with `-paymentsEnabled YES`
    /// to buy from RevenueCat's Test Store.
    static let paymentsOn: Bool = {
        #if DEBUG
        return paymentsEnabled || UserDefaults.standard.bool(forKey: "paymentsEnabled")
        #else
        return paymentsEnabled
        #endif
    }()

    /// Blank by default: with no key there are no plans and nothing is configured.
    static var revenueCatAPIKey: String {
        Bundle.main.object(forInfoDictionaryKey: "RevenueCatAPIKey") as? String ?? ""
    }
}
