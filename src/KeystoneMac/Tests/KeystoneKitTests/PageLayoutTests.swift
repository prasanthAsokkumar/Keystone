import Testing
@testable import KeystoneKit

struct PageLayoutTests {
    let defaults = ["week", "attention", "money", "comingUp", "cash"]

    @Test func withoutASavedOrderTheCardsKeepTheirFirstOrder() {
        #expect(PageLayout().arranged(defaults) == defaults)
    }

    @Test func aNewCardGoesAfterTheOneItFollowsByDefault() {
        let saved = PageLayout(order: ["money", "week", "cash"])
        // attention follows week, comingUp follows money.
        #expect(saved.arranged(defaults) == ["money", "comingUp", "week", "attention", "cash"])
    }

    @Test func aCardThatIsGoneIsDropped() {
        #expect(PageLayout(order: ["cash", "old", "week"]).arranged(["week", "cash"]) == ["cash", "week"])
    }

    @Test func movingUpAndDownSwapsWithTheNeighbourShown() {
        var layout = PageLayout()
        layout.move("money", by: -1, shown: defaults, defaults: defaults)
        #expect(layout.arranged(defaults) == ["week", "money", "attention", "comingUp", "cash"])
        layout.move("week", by: 1, shown: defaults, defaults: defaults)
        #expect(layout.arranged(defaults) == ["money", "week", "attention", "comingUp", "cash"])
    }

    @Test func movingSkipsCardsThatArentShown() {
        var layout = PageLayout()
        let shown = ["week", "money", "comingUp", "cash"]
        layout.move("money", by: -1, shown: shown, defaults: defaults)
        #expect(layout.arranged(defaults) == ["money", "week", "attention", "comingUp", "cash"])
    }

    @Test func theFirstCardCantMoveUpNorTheLastDown() {
        #expect(!PageLayout.canMove("week", by: -1, shown: defaults))
        #expect(!PageLayout.canMove("cash", by: 1, shown: defaults))
        #expect(PageLayout.canMove("cash", by: -1, shown: defaults))
        var layout = PageLayout()
        layout.move("week", by: -1, shown: defaults, defaults: defaults)
        #expect(layout.isDefault)
    }

    @Test func foldsAndOrderAreKeptPerPage() {
        var layout = PageLayout()
        layout.move("cash", by: -1, shown: defaults, defaults: defaults)
        layout.toggleFold("attention")
        let lines = PageLayouts.write(layout, page: .overview, into: ["insurance.folded=cover"])
        #expect(PageLayouts.read(lines, page: .overview) == layout)
        #expect(PageLayouts.read(lines, page: .insurance) == PageLayout(folded: ["cover"]))
        layout.toggleFold("attention")
        #expect(layout.folded.isEmpty)
        #expect(PageLayouts.write(PageLayout(), page: .overview, into: lines) == ["insurance.folded=cover"])
    }
}
