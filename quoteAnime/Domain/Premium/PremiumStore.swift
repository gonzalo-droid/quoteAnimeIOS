import Foundation

/// One plan of the current RevenueCat offering, as the paywall needs to show it. Which plans
/// exist, their prices and their trials come from the store; nothing is hardcoded.
struct SubscriptionOffer: Identifiable, Hashable {
    enum PeriodUnit: Hashable {
        case day, week, month, year

        /// Rough lengths, same as Android's: only used to say "N días de prueba gratis".
        var days: Int {
            switch self {
            case .day:   return 1
            case .week:  return 7
            case .month: return 30
            case .year:  return 365
            }
        }
    }

    /// RevenueCat package identifier.
    let id: String
    /// Already localised by the store, currency symbol included. Never reformatted.
    let formattedPrice: String
    let periodUnit: PeriodUnit
    let periodValue: Int
    /// Days of introductory free trial, or `nil` when the plan has none or the user already used it.
    let freeTrialDays: Int?
}

/// Why a purchase or a restore did not go through, at the granularity the user is told about.
/// The store's own debug text is deliberately kept out of the UI.
enum PremiumErrorReason: Equatable {
    case network
    case storeUnavailable
    case unknown
}

enum PremiumPurchaseOutcome: Equatable {
    case success
    /// Ask to Buy, or a payment that needs the bank's confirmation. The entitlement arrives later.
    case pending
    case cancelled
    case failed(PremiumErrorReason)
}

enum PremiumRestoreOutcome: Equatable {
    case restored
    case nothingToRestore
    /// The user closed the App Store sign-in.
    case cancelled
    case failed(PremiumErrorReason)
}

/// The purchasing side of premium, mirroring Android's `BillingRepository`. Entitlement itself
/// is not here — that is `PremiumEntitlementSource`.
protocol PremiumStore: AnyObject {
    /// Empty means "no plans to show" — the paywall's empty state. Failures are not distinguished
    /// from an empty catalogue, because the user can do the same thing about either.
    func loadOffers() async -> [SubscriptionOffer]

    func purchase(_ offer: SubscriptionOffer) async -> PremiumPurchaseOutcome

    func restore() async -> PremiumRestoreOutcome
}
