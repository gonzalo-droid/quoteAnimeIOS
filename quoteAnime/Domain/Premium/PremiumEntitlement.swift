import Foundation
import Combine

/// Where `isPremium` comes from: RevenueCat, wrapped by a QA override in DEBUG builds.
///
/// The protocol exists so the gate, the feature gates and their tests never link RevenueCat.
protocol PremiumEntitlementSource: AnyObject {
    var isPremium: Bool { get }

    /// Emits the current value on subscription and again on every change.
    var isPremiumPublisher: AnyPublisher<Bool, Never> { get }

    /// Re-read the store. Called at launch and on every return to the foreground.
    func refresh() async
}

/// Premium without paying, compiled only into DEBUG builds. Backs the "(solo pruebas)" buttons.
protocol TestPremiumControlling: AnyObject {
    func setTestPremium(_ enabled: Bool)
}
