import Testing
@testable import KeystoneKit

struct NewThingTests {
    @Test func eachPlaceHasItsMainThing() {
        #expect(NewThing.main(place: "documents", tab: nil) == .document)
        #expect(NewThing.main(place: "agenda", tab: "tasks") == .task)
        #expect(NewThing.main(place: "agenda", tab: "appointments") == .appointment)
        #expect(NewThing.main(place: "household", tab: nil) == .member)
        #expect(NewThing.main(place: "insurance", tab: nil) == .policy)
        #expect(NewThing.main(place: "contracts", tab: "warranties") == .warranty)
        #expect(NewThing.main(place: "contracts", tab: "dates") == .date)
        #expect(NewThing.main(place: "debtsAndAssets", tab: "assets") == .asset)
        #expect(NewThing.main(place: "debtsAndAssets", tab: "debts") == .debt)
        #expect(NewThing.main(place: "planning", tab: nil) == .goal)
        #expect(NewThing.main(place: "notes", tab: nil) == .note)
        #expect(NewThing.main(place: "overview", tab: nil) == .expense)
    }
}
