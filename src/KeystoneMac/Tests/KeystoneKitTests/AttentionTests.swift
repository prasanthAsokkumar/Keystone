import Testing
@testable import KeystoneKit

struct AttentionTests {
    let today = Day(2026, 12, 4)

    @Test func billsOverdueAndThisWeek() {
        #expect(AttentionWindow.bill(due: Day(2026, 12, 3), today: today) == .overdue)
        #expect(AttentionWindow.bill(due: today, today: today) == .thisWeek)
        #expect(AttentionWindow.bill(due: Day(2026, 12, 11), today: today) == .thisWeek)
        #expect(AttentionWindow.bill(due: Day(2026, 12, 12), today: today) == nil)
    }

    @Test func tasksWhenTheirDayHasCome() {
        #expect(AttentionWindow.task(due: today, today: today))
        #expect(AttentionWindow.task(due: Day(2026, 11, 30), today: today))
        #expect(!AttentionWindow.task(due: Day(2026, 12, 5), today: today))
        #expect(!AttentionWindow.task(due: nil, today: today))
    }

    @Test func noticeDeadlinesWithinSixtyDays() {
        #expect(AttentionWindow.notice(cancelBy: today.adding(days: 60), today: today))
        #expect(!AttentionWindow.notice(cancelBy: today.adding(days: 61), today: today))
        #expect(!AttentionWindow.notice(cancelBy: today.adding(days: -1), today: today))
    }

    @Test func datesInTheirOwnLeadTime() {
        #expect(AttentionWindow.date(next: today.adding(days: 90), leadDays: 90, today: today))
        #expect(!AttentionWindow.date(next: today.adding(days: 91), leadDays: 90, today: today))
        #expect(!AttentionWindow.date(next: today.adding(days: 20), leadDays: 14, today: today))
    }

    @Test func warrantiesEndingWithinAMonth() {
        #expect(AttentionWindow.warranty(until: today.adding(days: 30), today: today))
        #expect(!AttentionWindow.warranty(until: today.adding(days: 31), today: today))
        #expect(!AttentionWindow.warranty(until: today.adding(days: -1), today: today))
    }

    @Test func medicinesRunningOutOrPrescriptionEnding() {
        let soon = today.adding(days: 7), later = today.adding(days: 8)
        #expect(AttentionWindow.medicine(runsOut: soon, prescriptionUntil: nil, today: today) == .runsOut(soon))
        #expect(AttentionWindow.medicine(runsOut: later, prescriptionUntil: nil, today: today) == nil)
        #expect(AttentionWindow.medicine(runsOut: later, prescriptionUntil: today.adding(days: 14), today: today)
                == .prescriptionEnds(today.adding(days: 14)))
        #expect(AttentionWindow.medicine(runsOut: soon, prescriptionUntil: today, today: today) == .runsOut(soon))
        #expect(AttentionWindow.medicine(runsOut: nil, prescriptionUntil: today.adding(days: 15), today: today) == nil)
    }

    @Test func hiddenKindsLeaveAndUrgentOnesComeFirst() {
        let items = [
            AttentionItem(kind: .warranty, title: "Warranty", detail: "", isUrgent: false, target: 1),
            AttentionItem(kind: .bill, title: "Bill this week", detail: "", isUrgent: false, target: 2),
            AttentionItem(kind: .task, title: "Overdue task", detail: "", isUrgent: true, target: 3),
            AttentionItem(kind: .deadline, title: "Cancel", detail: "", isUrgent: false, target: 4),
        ]
        #expect(AttentionItem.arrange(items, hidden: []).map(\.target) == [3, 2, 4, 1])
        #expect(AttentionItem.arrange(items, hidden: [.task, .warranty]).map(\.target) == [2, 4])
        #expect(AttentionItem.arrange(items, hidden: Set(AttentionKind.allCases)).isEmpty)
    }
}
