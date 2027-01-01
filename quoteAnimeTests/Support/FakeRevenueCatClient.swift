import Foundation
@testable import quoteAnime

final class FakeRevenueCatClient: RevenueCatClient {
    var isConfigured = true
    var cached: () async throws -> Bool = { false }
    var fresh: () async throws -> Bool = { false }
    var onPurchase: () async throws -> Bool = { true }
    var onRestore: () async throws -> Bool = { false }
    var onOffers: () async throws -> [SubscriptionOffer] = { [] }

    private(set) var startCount = 0
    private(set) var readCount = 0
    private(set) var freshCount = 0
    private(set) var purchaseCount = 0
    private(set) var onCustomerChanged: (() -> Void)?

    func start(onCustomerChanged: @escaping () -> Void) -> Bool {
        startCount += 1
        self.onCustomerChanged = onCustomerChanged
        return isConfigured
    }

    func isPremium(fresh: Bool) async throws -> Bool {
        if fresh {
            freshCount += 1
            return try await self.fresh()
        }
        readCount += 1
        return try await cached()
    }

    func offers() async throws -> [SubscriptionOffer] { try await onOffers() }

    func purchase(offerId: String) async throws -> Bool {
        purchaseCount += 1
        return try await onPurchase()
    }

    func restore() async throws -> Bool { try await onRestore() }
}

/// Something a test opens when it wants, like the store's sheet or a slow server.
@MainActor
final class Latch {
    private var isOpen = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func wait() async {
        if isOpen { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    func open() {
        isOpen = true
        waiters.forEach { $0.resume() }
        waiters = []
    }
}
