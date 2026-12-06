import Testing
@testable import KeystoneKit

struct RecordPaperTests {
    @Test func theModelsContractWordsAreKnown() {
        #expect(RecordPapers.contractKind("mobile") == .mobile)
        #expect(RecordPapers.contractKind("tv_and_streaming") == .tv)
        #expect(RecordPapers.contractKind("energy") == .electricity)
        #expect(RecordPapers.contractKind("subscription") == .membership)
        #expect(RecordPapers.contractKind("") == nil)
    }

    @Test func theModelsDateWordsAreKnown() {
        #expect(RecordPapers.dateKind("identity_card") == .idCard)
        #expect(RecordPapers.dateKind("driving_licence") == .drivingLicence)
        #expect(RecordPapers.dateKind("car_inspection") == .mfk)
        #expect(RecordPapers.dateKind("Passport") == .passport)
        #expect(RecordPapers.dateKind("boarding_pass") == nil)
    }
}
