import Foundation
import Testing
@testable import KeystoneKit

@Suite("Household")
struct HouseholdTests {
    @Test func ageCountsFromTheBirthday() {
        let born = Day(1988, 9, 3)
        #expect(Household.age(born: born, on: Day(2026, 9, 2)) == 37)
        #expect(Household.age(born: born, on: Day(2026, 9, 3)) == 38)
        #expect(Household.age(born: Day(2020, 2, 29), on: Day(2021, 2, 28)) == 0)
    }

    @Test func healthSummaryLeavesOutEmptyFields() {
        let text = Household.healthSummary(name: "Anna Meier", born: "3 Sep 1988",
                                           fields: [("Blood type", "A+"), ("Allergies", "Penicillin\nPollen"), ("Conditions", " ")])
        #expect(text == "Anna Meier (3 Sep 1988)\nBlood type: A+\nAllergies: Penicillin; Pollen\n")
    }
}

struct PersonViewTests {
    @Test func everyoneShowsAll() {
        #expect(PersonView.shows(item: Optional<Int>.none, person: nil))
        #expect(PersonView.shows(item: 1, person: nil))
    }

    @Test func aPersonShowsOnlyTheirOwnAndLeavesSharedOut() {
        #expect(PersonView.shows(item: 1, person: 1))
        #expect(!PersonView.shows(item: 2, person: 1))
        #expect(!PersonView.shows(item: Optional<Int>.none, person: 1))
    }
}
