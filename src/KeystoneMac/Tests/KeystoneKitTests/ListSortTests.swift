import Testing
@testable import KeystoneKit

struct ListSortTests {
    @Test func readsAndWritesSavedSorts() {
        let sorts = ["policies": ListSort(column: "deadline", ascending: true), "documents": ListSort(column: "date", ascending: false)]
        let saved = ListSort.write(sorts)
        #expect(saved == ["documents=date-", "policies=deadline+"])
        #expect(ListSort.read(saved) == sorts)
        #expect(ListSort.read(["broken", "x=", "y=name"]).isEmpty)
        #expect(ListSort.manual.isManual && ListSort(text: "manual+") == .manual)
    }

    @Test func droppingOnAnItemTakesItsPlace() {
        let ids = ["a", "b", "c", "d"]
        #expect(Reorder.move(ids, "d", onto: "b") == ["a", "d", "b", "c"])   // up: before it
        #expect(Reorder.move(ids, "a", onto: "c") == ["b", "c", "a", "d"])   // down: after it
        #expect(Reorder.move(ids, "b", onto: "b") == ids)
        #expect(Reorder.move(ids, "x", onto: "b") == ids)
    }
}
