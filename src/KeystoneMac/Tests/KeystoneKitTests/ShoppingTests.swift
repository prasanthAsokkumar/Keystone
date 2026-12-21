import Foundation
import Testing
@testable import KeystoneKit

/// S-087: the shopping list's groups, and what a phone shows before the Mac has heard of it.
struct ShoppingTests {
    @Test(arguments: [("Milch", ShoppingGroup.groceries), ("2 l Vollmilch", .groceries), ("Olive oil", .groceries), ("Früchte", .groceries), ("Rüebli", .groceries),
                      ("Dishwasher tablets", .supplies), ("WC-Papier", .supplies), ("Geschirrspültabs", .supplies),
                      ("New sofa", .home), ("Esstisch", .home), ("Kühlschrank", .home), ("Baby stroller", .children), ("Baby roller", .children),
                      ("Kinderwagen", .children), ("Kinderbett", .children), ("Winterschuhe", .clothes), ("Reisetasche", .other), ("Geschenk für Oma", .other), ("", .other)])
    func guessesTheGroup(name: String, group: ShoppingGroup) {
        #expect(ShoppingGroup.guess(name) == group)
    }

    @Test func theSameThingIsTheSame() {
        #expect(Shopping.key("  Crème   fraîche ") == Shopping.key("creme Fraiche"))
        #expect(Shopping.key("Milch") != Shopping.key("Milchreis"))
    }

    private func snapshot() -> PhoneSnapshot {
        var snapshot = PhoneSnapshot(madeAt: Date(timeIntervalSince1970: 1_800_000_000), person: "Anna Meier", isAdmin: false)
        snapshot.shopping = [.init(id: "a", name: "Milk", group: "groceries", addedBy: "Lukas Meier")]
        return snapshot
    }

    @Test func aPhoneShowsItsOwnChangesAtOnce() throws {
        let sofa = PhoneChange(kind: .shopping, title: "Sofa", amount: 1_890)
        let same = PhoneChange(kind: .shopping, title: "milk")
        let added = snapshot().applying([sofa, same])
        #expect(added.shopping?.map(\.name) == ["Milk", "Sofa"])
        #expect(added.shopping?.last?.group == "home" && added.shopping?.last?.price == 1_890 && added.shopping?.last?.addedBy == "Anna Meier")

        let id = sofa.id.uuidString
        var changed = PhoneChange(kind: .shoppingChanged, target: id, title: "Corner sofa", category: "other")
        changed.notes = "Grey"
        let after = added.applying([changed, PhoneChange(kind: .shoppingBought, day: Day(2026, 12, 21), target: "a")])
        #expect(after.shopping?.last?.name == "Corner sofa" && after.shopping?.last?.price == nil && after.shopping?.last?.notes == "Grey")
        #expect(after.shopping?.first?.boughtOn == Day(2026, 12, 21))
        #expect(after.applying([PhoneChange(kind: .shoppingBought, target: "a")]).shopping?.first?.boughtOn == nil)
        #expect(after.applying([PhoneChange(kind: .shoppingDeleted, target: "a")]).shopping?.map(\.name) == ["Corner sofa"])
    }

    @Test func anOlderMacSaysNothingOfAList() throws {
        var old = snapshot()
        old.shopping = nil
        let back = try PhoneCoding.decode(PhoneSnapshot.self, from: PhoneCoding.encode(old))
        #expect(back.shopping == nil && back.applying([PhoneChange(kind: .shopping, title: "Milk")]).shopping == nil)
    }

    @Test func theListTravelsWhole() throws {
        #expect(try PhoneCoding.decode(PhoneSnapshot.self, from: PhoneCoding.encode(snapshot())) == snapshot())
    }
}
