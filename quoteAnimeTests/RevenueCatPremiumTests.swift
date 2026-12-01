import Foundation
import Combine
import Testing
@testable import quoteAnime

/// Android's `BillingRepositoryImplTest`, case by case, plus what only happens on iOS.
@Suite("RevenueCatPremium")
@MainActor
final class RevenueCatPremiumTests {
    private struct Unexpected: Error {}

    private let client = FakeRevenueCatClient()
    private let testDefaults = TestDefaults()
    private let offer = SubscriptionOfferFixture.make()
    private var recorded: [String] = []
    private lazy var premium = RevenueCatPremium(
        client: client,
        defaults: testDefaults.defaults,
        record: { [unowned self] _, source in recorded.append(source) }
    )

    deinit { testDefaults.tearDown() }

    private func startPremium() {
        testDefaults.defaults.set(true, forKey: RevenueCatPremium.cacheKey)
    }

    private var stored: Bool? { testDefaults.defaults.object(forKey: RevenueCatPremium.cacheKey) as? Bool }

    private func fail(_ failure: RevenueCatError.Failure) -> () async throws -> Bool {
        { throw RevenueCatError(failure: failure) }
    }

    private func settle() async {
        for _ in 0..<200 { await Task.yield() }
    }

    @Test("con las compras apagadas nada llega al SDK ni al entitlement")
    func purchasesOff() async {
        client.isConfigured = false

        await premium.refresh()
        _ = await premium.purchase(offer)

        #expect(await premium.loadOffers().isEmpty)
        #expect(await premium.restore() == .failed(.unknown))
        #expect(stored == nil)
        #expect(client.readCount == 0)
        #expect(client.purchaseCount == 0)
    }

    @Test("crear el objeto no arranca el SDK y después arranca una sola vez")
    func startsLazilyAndOnce() async {
        #expect(premium.isPremium == false)
        #expect(client.startCount == 0)

        await premium.refresh()
        await premium.refresh()

        #expect(client.startCount == 1)
    }

    @Test("una sincronización guarda lo que responde RevenueCat")
    func syncWritesTheAnswer() async {
        client.cached = { true }
        await premium.refresh()
        #expect(stored == true)
        #expect(premium.isPremium)

        client.cached = { false }
        await premium.refresh()
        #expect(stored == false)
        #expect(premium.isPremium == false)
    }

    @Test("una sincronización fallida nunca toca el entitlement", arguments: RevenueCatError.Failure.allCases)
    func failedSyncWritesNothing(failure: RevenueCatError.Failure) async {
        client.cached = fail(failure)

        await premium.refresh()

        #expect(stored == nil)
        #expect(recorded == (failure == .network ? [] : ["billing_sync_entitlement"]))
    }

    @Test("un cambio que avisa el SDK relee el entitlement")
    func customerChangeRereads() async {
        await premium.refresh()
        client.cached = { true }

        client.onCustomerChanged?()
        await settle()

        #expect(premium.isPremium)
    }

    @Test("una sincronización que empezó antes de la compra no la pisa")
    func staleSyncCannotOverwriteAPurchase() async {
        let staleRead = Latch()
        client.cached = { await staleRead.wait(); return false }
        async let sync: Void = premium.refresh()
        await settle()
        async let purchase = premium.purchase(offer)
        await settle()

        staleRead.open()
        await sync

        #expect(await purchase == .success)
        #expect(stored == true)
    }

    @Test("una compra da premium y lo dice")
    func purchaseGrants() async {
        #expect(await premium.purchase(offer) == .success)
        #expect(stored == true)
    }

    @Test("una compra pendiente o cancelada no da nada ni se reporta", arguments: [
        (RevenueCatError.Failure.pending, PremiumPurchaseOutcome.pending), (.cancelled, .cancelled),
    ])
    func pendingAndCancelled(failure: RevenueCatError.Failure, expected: PremiumPurchaseOutcome) async {
        client.onPurchase = fail(failure)

        #expect(await premium.purchase(offer) == expected)
        #expect(stored == nil)
        #expect(recorded.isEmpty)
    }

    @Test("los fallos de compra llegan con su motivo", arguments: [
        (RevenueCatError.Failure.network, PremiumErrorReason.network, 0),
        (.storeUnavailable, .storeUnavailable, 1),
        (.other, .unknown, 1),
    ])
    func purchaseFailures(failure: RevenueCatError.Failure, reason: PremiumErrorReason, reports: Int) async {
        client.onPurchase = fail(failure)

        #expect(await premium.purchase(offer) == .failed(reason))
        #expect(stored == nil)
        #expect(recorded.count == reports)
    }

    @Test("una compra sin entitlement es un error y se reporta")
    func purchaseWithoutEntitlement() async {
        client.onPurchase = { false }

        #expect(await premium.purchase(offer) == .failed(.unknown))
        #expect(recorded == ["billing_purchase"])
    }

    @Test("restaurar distingue restaurado, nada, cancelado, sin red y fallido")
    func restoreOutcomes() async {
        client.onRestore = { true }
        #expect(await premium.restore() == .restored)
        client.onRestore = { false }
        #expect(await premium.restore() == .nothingToRestore)
        client.onRestore = fail(.cancelled)
        #expect(await premium.restore() == .cancelled)
        client.onRestore = fail(.network)
        #expect(await premium.restore() == .failed(.network))
        client.onRestore = fail(.other)
        #expect(await premium.restore() == .failed(.unknown))

        #expect(recorded == ["billing_restore"])
    }

    @Test("si los planes no cargan la lista queda vacía")
    func offersFailure() async {
        client.onOffers = { throw RevenueCatError(failure: .other) }

        #expect(await premium.loadOffers().isEmpty)
        #expect(recorded == ["billing_query_offers"])
    }

    @Test("quien paga conserva premium sin red aunque la caché haya vencido")
    func offlineKeepsPremium() async {
        startPremium()
        client.fresh = fail(.network)

        await premium.refresh()

        #expect(premium.isPremium)
        #expect(stored == true)
    }

    @Test("una caché inactiva se confirma con el servidor, que puede decir que sigue activo")
    func freshAnswerWins() async {
        startPremium()
        client.fresh = { true }

        await premium.refresh()

        #expect(premium.isPremium)
        #expect(client.freshCount == 1)
    }

    /// With no transactions on the device the SDK answers a restore from its cache.
    @Test("restaurar sin red tampoco quita premium")
    func restoreFromCacheKeepsPremium() async {
        startPremium()
        client.fresh = fail(.network)

        #expect(await premium.restore() == .failed(.network))
        #expect(premium.isPremium)
    }

    @Test("a quien no es premium no se le consulta el servidor en cada sincronización")
    func freeUserIsNotFetched() async {
        await premium.refresh()

        #expect(client.freshCount == 0)
    }

    @Test("un doble toque abre la tienda una vez y un toque posterior funciona")
    func doubleTap() async {
        let sheet = Latch()
        client.onPurchase = { await sheet.wait(); return true }

        async let first = premium.purchase(offer)
        async let second = premium.purchase(offer)
        await settle()
        sheet.open()

        #expect(await first == .success)
        #expect(await second == .success)
        #expect(client.purchaseCount == 1)

        _ = await premium.purchase(offer)
        #expect(client.purchaseCount == 2)
    }

    @Test("un plan que ya se tenía se recupera en vez de fallar")
    func alreadyOwnedRecovers() async {
        client.onPurchase = fail(.alreadyOwned)
        client.onRestore = { true }

        #expect(await premium.purchase(offer) == .success)
        #expect(premium.isPremium)
    }

    @Test("la hoja de la tienda abierta no bloquea una sincronización")
    func openSheetDoesNotBlockSyncs() async {
        let sheet = Latch()
        client.onPurchase = { await sheet.wait(); return true }
        async let purchase = premium.purchase(offer)
        await settle()

        await premium.refresh()

        #expect(client.readCount == 1)
        sheet.open()
        _ = await purchase
    }

    @Test("sólo avisa cuando el entitlement cambia")
    func publishesOnlyChanges() async {
        var values: [Bool] = []
        let cancellable = premium.isPremiumPublisher.sink { values.append($0) }
        client.cached = { true }

        await premium.refresh()
        await premium.refresh()

        #expect(values == [false, true])
        cancellable.cancel()
    }

    @Test("un error que no es de RevenueCat no rompe nada")
    func unexpectedErrors() async {
        client.cached = { throw Unexpected() }
        client.onPurchase = { throw Unexpected() }
        client.onRestore = { throw Unexpected() }
        client.onOffers = { throw Unexpected() }

        await premium.refresh()
        #expect(await premium.purchase(offer) == .failed(.unknown))
        #expect(await premium.restore() == .failed(.unknown))
        #expect(await premium.loadOffers().isEmpty)
        #expect(stored == nil)
    }

    @Test("sobrevive a reabrir la app")
    func persists() async {
        client.cached = { true }
        await premium.refresh()

        #expect(RevenueCatPremium(client: client, defaults: testDefaults.defaults, record: { _, _ in }).isPremium)
    }
}
