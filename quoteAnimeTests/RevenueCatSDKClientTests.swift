import Foundation
import RevenueCat
import Testing
@testable import quoteAnime

@Suite("RevenueCatSDKClient")
@MainActor
struct RevenueCatSDKClientTests {

    @Test("con los pagos apagados o sin clave el SDK no se configura", arguments: [
        (false, "appl_test"), (true, ""), (false, ""),
    ])
    func neverConfigures(payments: Bool, key: String) {
        #expect(RevenueCatSDKClient(paymentsEnabled: payments, apiKey: key).start {} == false)
        #expect(Purchases.isConfigured == false)
    }

    @Test("el build que se publica no trae clave ni configura nada")
    func shippedBuild() async {
        await PremiumServices.live.gate.refresh()
        #expect(await PremiumServices.live.store.loadOffers().isEmpty)
        #expect(Purchases.isConfigured == false)
    }

    @Test("cada error del SDK cae en su motivo", arguments: [
        (ErrorCode.purchaseCancelledError, RevenueCatError.Failure.cancelled),
        (.paymentPendingError, .pending),
        (.productAlreadyPurchasedError, .alreadyOwned),
        (.networkError, .network),
        (.offlineConnectionError, .network),
        (.storeProblemError, .storeUnavailable),
        (.purchaseNotAllowedError, .storeUnavailable),
        (.configurationError, .other),
    ])
    func errorMapping(code: ErrorCode, expected: RevenueCatError.Failure) {
        #expect(RevenueCatError.Failure(code) == expected)
    }
}
