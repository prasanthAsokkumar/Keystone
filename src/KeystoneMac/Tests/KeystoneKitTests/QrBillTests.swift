import Foundation
import Testing
@testable import KeystoneKit

@Suite("QR-bills")
struct QrBillTests {
    /// The example from the Swiss Payment Standards' QR-bill guidelines.
    static let example = """
        SPC
        0200
        1
        CH4431999123000889012
        S
        Robert Schneider AG
        Rue du Lac
        1268
        2501
        Biel
        CH







        1949.75
        CHF
        S
        Pia-Maria Rutschmann-Schnyder
        Grosse Marktgasse
        28
        9400
        Rorschach
        CH
        QRR
        210000000003139471430009017
        Auftrag vom 15.06.2020
        EPD
        //S1/10/10201409/11/200701/20/140.000-53/30/102673831/31/200615/32/7.7/33/7.7:10/40/0:30
        """

    @Test func readsThePaymentPart() throws {
        let bill = try #require(QrBill.parse(Self.example))
        #expect(bill.iban == "CH4431999123000889012")
        #expect(bill.formattedIban == "CH44 3199 9123 0008 8901 2")
        #expect(bill.creditor == "Robert Schneider AG")
        #expect(bill.amount == Decimal(string: "1949.75"))
        #expect(bill.referenceType == "QRR")
        #expect(bill.formattedReference == "21 00000 00003 13947 14300 09017")
        #expect(bill.message == "Auftrag vom 15.06.2020")
        #expect(bill.invoiceDate == Day(2020, 7, 1))
        #expect(bill.dueDate == Day(2020, 7, 31))
    }

    @Test(arguments: ["", "BCD\n002\n1\nSCT", "SPC\n0200\n1\nDE89370400440532013000"])
    func ignoresOtherCodes(_ payload: String) {
        #expect(QrBill.parse(payload) == nil)
    }

    @Test func anOpenAmountStaysEmpty() {
        var lines = Self.example.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        lines[18] = ""
        #expect(QrBill.parse(lines.joined(separator: "\n"))?.amount == nil)
    }

    @Test func discountTermsUseTheOneWithoutDiscount() {
        let dates = QrBill.billInformation("//S1/11/261115/40/2:10;0:30")
        #expect(dates.invoice == Day(2026, 11, 15))
        #expect(dates.due == Day(2026, 12, 15))
        #expect(QrBill.billInformation("//S1/40/0:30").due == nil)
    }
}

@Suite("Readings")
struct PaperReadingTests {
    @Test func qrValuesWinForAmountPayeeIbanAndReference() throws {
        let bill = try #require(QrBill.parse(QrBillTests.example))
        let guessed = PaperReading(sender: "Schneider", amount: 1900, iban: "CH00", reference: "x", date: Day(2020, 7, 2))
        let merged = guessed.with(bill)
        #expect(merged.amount == Decimal(string: "1949.75"))
        #expect(merged.sender == "Robert Schneider AG")
        #expect(merged.iban == "CH4431999123000889012")
        #expect(merged.reference == "210000000003139471430009017")
        // A date read from the paper stays; the QR's due date fills the gap.
        #expect(merged.date == Day(2020, 7, 2))
        #expect(merged.dueDate == Day(2020, 7, 31))
    }

    @Test func noBillChangesNothing() {
        let reading = PaperReading(sender: "IWB", amount: 10)
        #expect(reading.with(nil) == reading)
    }
}
