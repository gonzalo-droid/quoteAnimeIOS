import Foundation

struct RevenueCatError: Error, CustomNSError, Equatable {
    enum Failure: Int, CaseIterable {
        case cancelled, pending, alreadyOwned, network, storeUnavailable, other
    }

    let failure: Failure
    var diagnostic = ""

    var errorCode: Int { failure.rawValue }
    var errorUserInfo: [String: Any] { [NSLocalizedDescriptionKey: diagnostic] }
}

/// Thin seam over the SDK's singleton, so the entitlement rules can be unit tested. A `Bool` is
/// whether `premium` is active.
protocol RevenueCatClient: AnyObject {
    /// `false` when purchases are off or there is no key: nothing else may be called.
    func start(onCustomerChanged: @escaping () -> Void) -> Bool

    /// `fresh` asks the server and fails offline; otherwise the SDK may answer from a stale cache.
    func isPremium(fresh: Bool) async throws -> Bool
    func offers() async throws -> [SubscriptionOffer]
    func purchase(offerId: String) async throws -> Bool
    /// The SDK may answer this one from its cache too, when the device has no transactions.
    func restore() async throws -> Bool
}
