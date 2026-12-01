import Foundation
import Combine

/// Purchases through RevenueCat, which validates them on its server — Android's
/// `BillingRepositoryImpl`. The flag in `UserDefaults` is what keeps Premium while offline.
@MainActor
final class RevenueCatPremium: PremiumEntitlementSource, PremiumStore {
    /// Not `pref_is_premium`: the pre-billing mock set that one for anyone who tapped "Suscribirme".
    static let cacheKey = "pref_premium_entitlement_cache"

    private let client: RevenueCatClient
    private let defaults: UserDefaults
    private let record: (Error, String) -> Void
    private let subject: CurrentValueSubject<Bool, Never>

    /// Started on first use, never in `init`: the gate exists before the app finishes launching.
    private lazy var isAvailable = client.start { [weak self] in
        // Re-reads instead of using what the SDK hands over, so it can't land on top of a purchase.
        Task { await self?.refresh() }
    }

    /// The last operation queued in `serialized`.
    private var lastOperation: Task<Void, Never>?
    private var purchaseInFlight: Task<PremiumPurchaseOutcome, Never>?

    init(
        client: RevenueCatClient,
        defaults: UserDefaults = .standard,
        record: ((Error, String) -> Void)? = nil
    ) {
        self.client = client
        self.defaults = defaults
        self.record = record ?? { CrashReporter.record($0, source: $1) }
        self.subject = CurrentValueSubject(defaults.bool(forKey: Self.cacheKey))
    }

    // MARK: - PremiumEntitlementSource

    var isPremium: Bool { subject.value }

    var isPremiumPublisher: AnyPublisher<Bool, Never> { subject.eraseToAnyPublisher() }

    func refresh() async {
        guard isAvailable else { return }
        await serialized { [self] in
            do {
                try await save(client.isPremium(fresh: false))
            } catch {
                report("sync_entitlement", error)
            }
        }
    }

    // MARK: - PremiumStore

    func loadOffers() async -> [SubscriptionOffer] {
        guard isAvailable else { return [] }
        do {
            return try await client.offers()
        } catch {
            report("query_offers", error)
            return []
        }
    }

    /// Outside `serialized`: the store's sheet can stay open for as long as the user wants. A
    /// second call while it is open gets the same outcome instead of a second sheet.
    func purchase(_ offer: SubscriptionOffer) async -> PremiumPurchaseOutcome {
        guard isAvailable else { return .failed(.storeUnavailable) }
        if let purchaseInFlight { return await purchaseInFlight.value }
        let task = Task { await buy(offer) }
        purchaseInFlight = task
        let outcome = await task.value
        purchaseInFlight = nil
        return outcome
    }

    func restore() async -> PremiumRestoreOutcome {
        guard isAvailable else { return .failed(.unknown) }
        return await serialized { [self] in
            do {
                return try await save(client.restore()) ? .restored : .nothingToRestore
            } catch {
                if failure(of: error) == .cancelled { return .cancelled }
                report("restore", error)
                return .failed(reason(for: error))
            }
        }
    }

    // MARK: - Internals

    private func buy(_ offer: SubscriptionOffer) async -> PremiumPurchaseOutcome {
        do {
            let answer: Bool
            do {
                answer = try await client.purchase(offerId: offer.id)
            } catch where failure(of: error) == .alreadyOwned {
                answer = try await client.restore()
            }
            let isPremium = try await serialized { [self] in
                await Result { try await save(answer) }
            }.get()
            guard isPremium else {
                throw RevenueCatError(failure: .other, diagnostic: "purchased without entitlement")
            }
            return .success
        } catch {
            switch failure(of: error) {
            case .cancelled: return .cancelled
            case .pending: return .pending
            default:
                report("purchase", error)
                return .failed(reason(for: error))
            }
        }
    }

    /// Premium is only taken away by a fresh answer from the server: the SDK's cache turns
    /// inactive on its own three days after its last fetch, and a restore may answer from it too.
    /// Throwing writes nothing. A user who isn't Premium has nothing to lose.
    @discardableResult
    private func save(_ answer: Bool) async throws -> Bool {
        let losesPremium = !answer && isPremium
        let confirmed = losesPremium ? try await client.isPremium(fresh: true) : answer
        defaults.set(confirmed, forKey: Self.cacheKey)
        if subject.value != confirmed { subject.send(confirmed) }
        return confirmed
    }

    /// Runs every read-then-write of the entitlement one at a time: otherwise a sync that read
    /// before a purchase completed could land its stale `false` on top of the purchase's `true`.
    private func serialized<T>(_ operation: @escaping () async -> T) async -> T {
        let previous = lastOperation
        let task = Task {
            await previous?.value
            return await operation()
        }
        lastOperation = Task { _ = await task.value }
        return await task.value
    }

    private func failure(of error: Error) -> RevenueCatError.Failure {
        (error as? RevenueCatError)?.failure ?? .other
    }

    private func reason(for error: Error) -> PremiumErrorReason {
        switch failure(of: error) {
        case .network: return .network
        case .storeUnavailable: return .storeUnavailable
        default: return .unknown
        }
    }

    /// Being offline is normal, not a defect.
    private func report(_ stage: String, _ error: Error) {
        guard failure(of: error) != .network else { return }
        record(error, "billing_\(stage)")
    }
}

private extension Result where Failure == Error {
    init(_ body: () async throws -> Success) async {
        do { self = .success(try await body()) } catch { self = .failure(error) }
    }
}
