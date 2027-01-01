import Foundation
import Testing
@testable import quoteAnime

@Suite("Candado del widget por hábito")
@MainActor
final class HabitWidgetLockTests {
    private struct Unavailable: Error {}

    private let group = TestDefaults()
    private let source = FakeEntitlementSource()
    private var kinds: [String]? = []
    private var asked = 0
    private var reloads = 0

    deinit { group.tearDown() }

    /// A new launch of the app over the same App Group.
    private func launch(payments: Bool = true) -> HabitWidgetLock {
        HabitWidgetLock(
            premiumGate: PremiumGate(source: source, paymentsEnabled: payments),
            defaults: group.defaults,
            placedKinds: { [unowned self] in
                asked += 1
                guard let kinds else { throw Unavailable() }
                return kinds
            },
            reload: { [unowned self] in reloads += 1 }
        )
    }

    private func existingUser() { group.defaults.set(Data(), forKey: HabitWidgetSharedKeys.snapshot) }

    private var isLocked: Bool { group.defaults.bool(forKey: HabitWidgetLock.lockedKey) }

    @Test("con los pagos apagados no bloquea ni decide nada")
    func paymentsOff() async {
        existingUser()
        await launch(payments: false).update()

        #expect(isLocked == false)
        #expect(asked == 0)
        #expect(group.defaults.object(forKey: HabitWidgetLock.keptKey) == nil)
    }

    @Test("sin Premium y sin widget de antes se bloquea; con Premium se abre")
    func followsPremium() async {
        existingUser()
        kinds = ["RoutineSummaryWidget"]
        let lock = launch()
        await lock.update()
        #expect(isLocked)

        source.set(true)
        await lock.update()
        #expect(isLocked == false)

        source.set(false)
        await lock.update()
        #expect(isLocked)
        #expect(reloads == 3)
    }

    @Test("quien ya tenía uno al actualizar lo conserva, y sólo se pregunta una vez")
    func alreadyPlacedIsKept() async {
        existingUser()
        kinds = ["HabitWidget"]
        await launch().update()
        #expect(isLocked == false)

        kinds = []
        await launch().update()
        #expect(isLocked == false)
        #expect(asked == 1)
    }

    @Test("uno agregado después de decidir no cuenta")
    func addedLaterIsLocked() async {
        existingUser()
        await launch().update()
        kinds = ["HabitWidget"]

        await launch().update()

        #expect(isLocked)
    }

    @Test("una instalación nueva no tiene nada que conservar, aunque agregue el widget antes de abrir la app")
    func freshInstall() async {
        kinds = ["HabitWidget"]
        let lock = launch()
        existingUser() // the app writes its first snapshot before WidgetCenter answers
        await lock.update()

        #expect(isLocked)
        #expect(asked == 0)
    }

    @Test("uno puesto mientras los pagos estaban apagados se conserva")
    func placedWhileFree() async {
        await launch(payments: false).update()
        existingUser()
        kinds = ["HabitWidget"]

        await launch().update()

        #expect(isLocked == false)
    }

    @Test("si WidgetCenter falla no se bloquea nada y se vuelve a preguntar")
    func failureAsksAgain() async {
        existingUser()
        kinds = nil
        await launch().update()
        #expect(isLocked == false)

        kinds = ["HabitWidget"]
        await launch().update()
        #expect(isLocked == false)
        #expect(asked == 2)
    }

    @Test("sin App Group no se cae")
    func noAppGroup() async {
        await HabitWidgetLock(
            premiumGate: PremiumGate(source: source), defaults: nil, placedKinds: { [] }, reload: {}
        ).update()
    }

    /// The extension keeps its own copy of the key.
    @Test("la extensión lee la misma clave")
    func sameKeyInTheExtension() throws {
        let file = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("QuoteAnimeWidget/WidgetSharedModel.swift")
        let text = try String(contentsOf: file, encoding: .utf8)
        #expect(text.contains("static let habitWidgetLocked  = \"\(HabitWidgetLock.lockedKey)\""))
    }
}
