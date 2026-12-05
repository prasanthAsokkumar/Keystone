import Testing
@testable import KeystoneKit

struct SearchTests {
    func item(_ kind: SearchKind, _ title: String, detail: String = "", fields: [String] = [], date: Day? = nil) -> SearchItem<String> {
        SearchItem(kind: kind, title: title, detail: detail, fields: fields, date: date, target: title)
    }

    @Test func everyWordMustMatchSomewhere() {
        let items = [item(.policy, "Basic health insurance", detail: "Alpina Health"),
                     item(.entry, "Health insurance premiums"),
                     item(.document, "Letter", fields: ["Your health insurance for 2027"])]
        #expect(Search.results(items, query: "health alpina").map(\.title) == ["Basic health insurance"])
        #expect(Search.results(items, query: "  ").isEmpty)
        #expect(Search.results(items, query: "insurance").count == 3)
    }

    @Test func titleMatchesComeBeforeTextMatches() {
        let items = [item(.document, "Letter", fields: ["insurance"], date: Day(2026, 12, 1)),
                     item(.entry, "Car tax", detail: "insurance", date: Day(2026, 11, 1)),
                     item(.policy, "Reinsurance note"),
                     item(.policy, "Insurance card")]
        #expect(Search.results(items, query: "insurance").map(\.title)
                == ["Insurance card", "Reinsurance note", "Letter", "Car tax"])
    }

    @Test func ignoresCaseAndAccents() {
        let items = [item(.contract, "Zürich Rückversicherung")]
        #expect(Search.results(items, query: "zurich ruck").count == 1)
    }

    @Test func byKindThenNewerThenTitle() {
        let items = [item(.note, "Gift b"), item(.entry, "Gift old", date: Day(2025, 1, 1)), item(.task, "Gift a"),
                     item(.entry, "Gift new", date: Day(2026, 1, 1)), item(.note, "Gift a"), item(.policy, "Gift cover")]
        #expect(Search.results(items, query: "gift").map { "\($0.kind) \($0.title)" }
                == ["policy Gift cover", "task Gift a", "note Gift a", "note Gift b", "entry Gift new", "entry Gift old"])
    }

    @Test func keepsAtMostTheLimit() {
        let items = (1...150).map { item(.entry, "Groceries \($0)") }
        #expect(Search.results(items, query: "groceries").count == Search.limit)
    }
}
