import Foundation
import Testing
@testable import KeystoneKit

@Suite("Medical bills to claim back")
struct HealthClaimTests {
    private func medical(_ title: String, _ sender: String, _ category: String = "") -> Bool {
        HealthClaims.isMedicalBill(title: title, sender: sender, category: category, healthInsurers: ["Helsana"])
    }

    @Test func findsBillsFromDoctorsOnly() {
        #expect(medical("Dentist check-up", "Zahnarztpraxis Basel"))
        #expect(medical("Facture", "Hôpital du Jura"))
        #expect(medical("Rechnung 4711", "Meier & Co", "Medical costs"))
        #expect(!medical("Impfung Kater", "Tierarztpraxis am Rhein"))
        #expect(!medical("Leistungsabrechnung Physiotherapie", "Helsana"))
        #expect(!medical("Prämie Januar", "Helsana", "Medical costs"))
        #expect(!medical("Electricity Q4", "IWB Basel"))
    }

    @Test func attentionAfterAMonthAndAWhile() {
        let today = Day(2026, 12, 19)
        #expect(!HealthClaims.needsAttention(.toSend, billDate: today.adding(days: -29), today: today))
        #expect(HealthClaims.needsAttention(.toSend, billDate: today.adding(days: -30), today: today))
        #expect(!HealthClaims.needsAttention(.toSend, billDate: Day(2021, 12, 1), today: today))
        #expect(HealthClaims.needsAttention(.waiting(since: today.adding(days: -45)), billDate: today.adding(days: -60), today: today))
        #expect(!HealthClaims.needsAttention(.done, billDate: today.adding(days: -60), today: today))
    }

    @Test func stageFollowsTheDates() {
        let day = Day(2026, 12, 1)
        #expect(HealthClaims.stage(sentOn: nil, doneOn: nil, nothingToClaim: false) == .toSend)
        #expect(HealthClaims.stage(sentOn: day, doneOn: nil, nothingToClaim: false) == .waiting(since: day))
        #expect(HealthClaims.stage(sentOn: day, doneOn: day, nothingToClaim: false) == .done)
        #expect(HealthClaims.stage(sentOn: nil, doneOn: nil, nothingToClaim: true) == .nothingToClaim)
    }
}
