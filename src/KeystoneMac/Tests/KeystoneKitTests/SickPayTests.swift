import Testing
@testable import KeystoneKit

struct SickPayTests {
    @Test func bernScaleFollowsYearsOfService() {
        let start = Day(2020, 3, 1)
        #expect(SickPay.bernScale(started: start, today: Day(2020, 5, 31)) == nil)
        #expect(SickPay.bernScale(started: start, today: Day(2020, 6, 1)) == .weeks(3))
        #expect(SickPay.bernScale(started: start, today: Day(2021, 2, 28)) == .weeks(3))
        #expect(SickPay.bernScale(started: start, today: Day(2021, 3, 1)) == .months(1))
        #expect(SickPay.bernScale(started: start, today: Day(2023, 6, 1)) == .months(2))
        #expect(SickPay.bernScale(started: start, today: Day(2024, 3, 1)) == .months(3))
        #expect(SickPay.bernScale(started: start, today: Day(2029, 3, 1)) == .months(4))
    }

    @Test func certificateIsDueOnDayN() {
        let spell = SickSpell(from: Day(2026, 11, 30))
        #expect(spell.certificateDue(fromDay: 3) == Day(2026, 12, 2))
        #expect(spell.certificateDue(fromDay: 1) == Day(2026, 11, 30))
        #expect(spell.certificateDue(fromDay: 0) == Day(2026, 11, 30))
        #expect(!spell.needsCertificate(today: Day(2026, 12, 1), fromDay: 3))
        #expect(spell.needsCertificate(today: Day(2026, 12, 2), fromDay: 3))
        #expect(!SickSpell(from: Day(2026, 11, 30), certificateSent: true).needsCertificate(today: Day(2026, 12, 5), fromDay: 3))
    }

    @Test func daysAndOngoing() {
        let today = Day(2026, 12, 5)
        let open = SickSpell(from: Day(2026, 12, 3))
        #expect(open.isOngoing(today: today))
        #expect(open.days(today: today) == 3)
        let backToday = SickSpell(from: Day(2026, 12, 3), to: today)
        #expect(!backToday.isOngoing(today: today))
        #expect(backToday.days(today: today) == 3)
        let ahead = SickSpell(from: Day(2026, 12, 3), to: Day(2026, 12, 9))
        #expect(ahead.isOngoing(today: today))
        #expect(ahead.days(today: today) == 3)
    }

    @Test func totalsPerYearSplitOverNewYear() {
        let today = Day(2026, 12, 5)
        let spells = [SickSpell(from: Day(2025, 12, 30), to: Day(2026, 1, 2)),
                      SickSpell(from: Day(2026, 3, 10), to: Day(2026, 3, 12)),
                      SickSpell(from: Day(2027, 1, 5), to: Day(2027, 1, 6))]
        let totals = SickSpell.totals(spells, today: today)
        #expect(totals.map(\.year) == [2026, 2025])
        #expect(totals.map(\.days) == [5, 2])
    }
}
