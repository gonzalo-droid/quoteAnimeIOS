import Foundation
import RevenueCat

final class RevenueCatSDKClient: NSObject, RevenueCatClient, PurchasesDelegate {
    private let paymentsEnabled: Bool
    private let apiKey: String
    private var packages: [String: Package] = [:]
    private var onCustomerChanged: (() -> Void)?

    init(paymentsEnabled: Bool, apiKey: String) {
        self.paymentsEnabled = paymentsEnabled
        self.apiKey = apiKey
    }

    func start(onCustomerChanged: @escaping () -> Void) -> Bool {
        guard paymentsEnabled, !apiKey.isEmpty else { return false }
        self.onCustomerChanged = onCustomerChanged
        Purchases.configure(
            with: Configuration.Builder(withAPIKey: apiKey)
                .with(deviceIdentifierCollectionMode: .functional)
                .build()
        )
        Purchases.shared.delegate = self
        return true
    }

    nonisolated func purchases(_ purchases: Purchases, receivedUpdated customerInfo: CustomerInfo) {
        Task { @MainActor in self.onCustomerChanged?() }
    }

    func isPremium(fresh: Bool) async throws -> Bool {
        try await translatingErrors {
            let info = try await Purchases.shared.customerInfo(
                fetchPolicy: fresh ? .fetchCurrent : .cachedOrFetched
            )
            // With the server down and no cache the SDK guesses from the device's transactions.
            if fresh, !info.hasPremium, info.entitlements.verification == .verifiedOnDevice {
                throw RevenueCatError(failure: .network, diagnostic: "computed on device")
            }
            return info.hasPremium
        }
    }

    func offers() async throws -> [SubscriptionOffer] {
        try await translatingErrors {
            let available = try await Purchases.shared.offerings().current?.availablePackages ?? []
            packages = Dictionary(available.map { ($0.identifier, $0) }) { first, _ in first }
            let eligibility = await Purchases.shared.checkTrialOrIntroDiscountEligibility(packages: available)
            return available.compactMap { package in
                guard let period = package.storeProduct.subscriptionPeriod else { return nil }
                return SubscriptionOffer(
                    id: package.identifier,
                    formattedPrice: package.storeProduct.localizedPriceString,
                    periodUnit: .init(period.unit),
                    periodValue: period.value,
                    freeTrialDays: eligibility[package]?.status == .eligible
                        ? package.storeProduct.introductoryDiscount?.freeTrialDays
                        : nil
                )
            }
        }
    }

    func purchase(offerId: String) async throws -> Bool {
        guard let package = packages[offerId] else {
            throw RevenueCatError(failure: .other, diagnostic: "unknown package \(offerId)")
        }
        return try await translatingErrors {
            let result = try await Purchases.shared.purchase(package: package)
            if result.userCancelled { throw RevenueCatError(failure: .cancelled) }
            return result.customerInfo.hasPremium
        }
    }

    func restore() async throws -> Bool {
        try await translatingErrors { try await Purchases.shared.restorePurchases().hasPremium }
    }

    private func translatingErrors<T>(_ body: () async throws -> T) async throws -> T {
        do {
            return try await body()
        } catch let error as RevenueCatError {
            throw error
        } catch {
            throw RevenueCatError(
                failure: RevenueCatError.Failure(error as? ErrorCode),
                diagnostic: String(describing: error)
            )
        }
    }
}

extension RevenueCatError.Failure {
    init(_ code: ErrorCode?) {
        switch code {
        case .purchaseCancelledError: self = .cancelled
        case .paymentPendingError: self = .pending
        case .productAlreadyPurchasedError: self = .alreadyOwned
        case .networkError, .offlineConnectionError, .productRequestTimedOut: self = .network
        case .storeProblemError, .purchaseNotAllowedError: self = .storeUnavailable
        default: self = .other
        }
    }
}

private extension CustomerInfo {
    var hasPremium: Bool { entitlements["premium"]?.isActive == true }
}

private extension StoreProductDiscount {
    var freeTrialDays: Int? {
        guard paymentMode == .freeTrial else { return nil }
        return SubscriptionOffer.PeriodUnit(subscriptionPeriod.unit).days * subscriptionPeriod.value * numberOfPeriods
    }
}

private extension SubscriptionOffer.PeriodUnit {
    init(_ unit: RevenueCat.SubscriptionPeriod.Unit) {
        switch unit {
        case .day:   self = .day
        case .week:  self = .week
        case .month: self = .month
        case .year:  self = .year
        }
    }
}
