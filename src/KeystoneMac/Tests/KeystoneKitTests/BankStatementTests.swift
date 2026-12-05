import Foundation
import Testing
@testable import KeystoneKit

/// Made-up statements in each bank's layout (the Meier family in Basel).
struct BankStatementTests {
    static let camt053 = """
        <?xml version="1.0" encoding="UTF-8"?>
        <Document xmlns="urn:iso:std:iso:20022:tech:xsd:camt.053.001.04">
          <BkToCstmrStmt>
            <Stmt>
              <Acct><Id><IBAN>CH93 0076 2011 6238 5295 7</IBAN></Id></Acct>
              <Bal><Tp><CdOrPrtry><Cd>OPBD</Cd></CdOrPrtry></Tp><Amt Ccy="CHF">5000.00</Amt><CdtDbtInd>CRDT</CdtDbtInd><Dt><Dt>2026-10-31</Dt></Dt></Bal>
              <Bal><Tp><CdOrPrtry><Cd>CLBD</Cd></CdOrPrtry></Tp><Amt Ccy="CHF">8920.15</Amt><CdtDbtInd>CRDT</CdtDbtInd><Dt><Dt>2026-11-30</Dt></Dt></Bal>
              <Ntry>
                <Amt Ccy="CHF">7850.00</Amt><CdtDbtInd>CRDT</CdtDbtInd><Sts>BOOK</Sts>
                <BookgDt><Dt>2026-11-25</Dt></BookgDt><ValDt><Dt>2026-11-25</Dt></ValDt>
                <AcctSvcrRef>20261125-0001</AcctSvcrRef>
                <NtryDtls><TxDtls>
                  <RltdPties><Dbtr><Nm>Novatec AG</Nm></Dbtr></RltdPties>
                  <RmtInf><Ustrd>Lohn November 2026</Ustrd></RmtInf>
                </TxDtls></NtryDtls>
              </Ntry>
              <Ntry>
                <Amt Ccy="CHF">2450.00</Amt><CdtDbtInd>DBIT</CdtDbtInd><Sts><Cd>BOOK</Cd></Sts>
                <BookgDt><Dt>2026-11-01</Dt></BookgDt>
                <AcctSvcrRef>20261101-0007</AcctSvcrRef>
                <NtryDtls><TxDtls>
                  <RltdPties><Cdtr><Pty><Nm>Immobilien Basel AG</Nm></Pty></Cdtr></RltdPties>
                  <RmtInf><Ustrd>Mietzins Dezember</Ustrd></RmtInf>
                </TxDtls></NtryDtls>
              </Ntry>
              <Ntry>
                <Amt Ccy="CHF">479.85</Amt><CdtDbtInd>DBIT</CdtDbtInd><Sts>BOOK</Sts>
                <BookgDt><Dt>2026-11-20</Dt></BookgDt>
                <AcctSvcrRef>20261120-0003</AcctSvcrRef>
                <AddtlNtryInf>Sammelauftrag</AddtlNtryInf>
                <NtryDtls>
                  <TxDtls>
                    <Refs><EndToEndId>E2E-1</EndToEndId></Refs>
                    <AmtDtls><TxAmt><Amt Ccy="CHF">289.85</Amt></TxAmt></AmtDtls>
                    <RltdPties><Cdtr><Nm>IWB</Nm></Cdtr></RltdPties>
                  </TxDtls>
                  <TxDtls>
                    <Refs><EndToEndId>NOTPROVIDED</EndToEndId><AcctSvcrRef>SUB-2</AcctSvcrRef></Refs>
                    <AmtDtls><TxAmt><Amt Ccy="CHF">190.00</Amt></TxAmt></AmtDtls>
                    <RltdPties><Cdtr><Nm>Swisscom</Nm></Cdtr></RltdPties>
                  </TxDtls>
                </NtryDtls>
              </Ntry>
              <Ntry>
                <Amt Ccy="CHF">1000.00</Amt><CdtDbtInd>DBIT</CdtDbtInd><Sts>BOOK</Sts>
                <BookgDt><Dt>2026-11-26</Dt></BookgDt>
                <AcctSvcrRef>20261126-0002</AcctSvcrRef>
                <NtryDtls><TxDtls>
                  <RltdPties><Cdtr><Nm>Lukas Meier</Nm></Cdtr><CdtrAcct><Id><IBAN>CH56 0483 5012 3456 7800 9</IBAN></Id></CdtrAcct></RltdPties>
                  <RmtInf><Ustrd>Sparen</Ustrd></RmtInf>
                </TxDtls></NtryDtls>
              </Ntry>
              <Ntry>
                <Amt Ccy="CHF">55.00</Amt><CdtDbtInd>DBIT</CdtDbtInd><Sts>PDNG</Sts>
                <BookgDt><Dt>2026-11-30</Dt></BookgDt>
              </Ntry>
            </Stmt>
          </BkToCstmrStmt>
        </Document>
        """

    static let revolut = """
        USD Statement
        Revolut Bank UAB
        Where your transactions are remitted
        $0.00 $0.00 $0.00 $0.00
        CHF Statement
        Revolut Bank UAB
        Balance summary
        Where your transactions are remitted
        500.00 CHF 186.30 CHF 250.00 CHF 563.70 CHF
        Account transactions from November 1, 2026 to November 23, 2026
        Date Description Money out Money in Balance
        Nov 1, 2026 Apple Pay top-up by *1234 250.00 CHF 750.00 CHF
        From: *1234
        Nov 2, 2026 Migros 79.40 CHF 670.60 CHF
        To: Migros Basel
        Card: 400000******0000
        Nov 3, 2026 To Anna Meier 105.10 CHF 565.50 CHF
        Fee: 2.16 CHF 102.94 CHF
        40,000.00 LKR
        Nov 4, 2026 Transfer to Revolut Digital Assets Europe Ltd 1.80 CHF 563.70 CHF
        Purchase of ETH
        IBAN
        BIC
        LT000000000000000000
        REVOLT21
        """

    @Test func readsCamt053() throws {
        let statement = try BankStatements.camt(Data(Self.camt053.utf8))
        #expect(statement.iban == "CH9300762011623852957")
        #expect(statement.closingBalance == Decimal(string: "8920.15"))
        // The pending booking is left out; the collective booking becomes two lines.
        #expect(statement.lines.count == 5)
        #expect(statement.lines[0].amount == 7850)
        #expect(statement.lines[0].text == "Novatec AG: Lohn November 2026")
        #expect(statement.lines[0].reference == "20261125-0001")
        #expect(statement.lines[1].amount == -2450)
        #expect(statement.lines[1].text == "Immobilien Basel AG: Mietzins Dezember")
        #expect(statement.lines[2...3].map(\.amount) == [Decimal(string: "-289.85")!, -190])
        #expect(statement.lines[2...3].map(\.text) == ["IWB", "Swisscom"])
        #expect(statement.lines[2...3].map(\.reference) == ["E2E-1", "SUB-2"])
        #expect(statement.lines[4].counterIban == "CH5604835012345678009")
        #expect(statement.lines[0].date == Day(2026, 11, 25))
    }

    @Test func readsCsvWithOneAmountColumn() throws {
        // PostFinance-style: a few lines about the account before the header.
        let statement = try BankStatements.csv("""
            Datum von:;01.11.2026
            Konto:;CH12 0900 0000 1234 5678 9
            Währung:;CHF
            Buchungsdatum;Avisierungstext;Betrag;Valuta;Saldo
            30.11.2026;"MIGROS BASEL M-PARC, KARTE 1234";-87.40;30.11.2026;4'512.60
            25.11.2026;LOHN NOVATEC AG;7'850.00;25.11.2026;4'600.00
            ;Total;;;
            """.components(separatedBy: "\n"))
        #expect(statement.iban == "CH1209000000123456789")
        #expect(statement.lines.count == 2)
        #expect(statement.lines[0].amount == Decimal(string: "-87.40"))
        #expect(statement.lines[0].text == "MIGROS BASEL M-PARC, KARTE 1234")
        #expect(statement.closingBalance == Decimal(string: "4512.60"))
    }

    @Test func readsCsvWithDebitAndCreditColumns() throws {
        // UBS/ZKB-style: debits and credits in separate columns, text over several columns.
        let statement = try BankStatements.csv("""
            Abschlussdatum,Beschreibung1,Beschreibung2,Belastung,Gutschrift,Saldo
            2026-11-02,Swisscom (Schweiz) AG,Rechnung 10/2026,79.00,,1'921.00
            2026-11-05,Kantonale Steuerverwaltung,Ratenzahlung,"1,150.00",,771.00
            2026-11-25,Praxis Seefeld,Lohn,,"4,200.00","4,971.00"
            """.components(separatedBy: "\n"))
        #expect(statement.lines.map(\.amount) == [-79, -1150, 4200])
        #expect(statement.lines[0].text == "Swisscom (Schweiz) AG Rechnung 10/2026")
        #expect(statement.closingBalance == 4971)
    }

    @Test func readsEuropeanNumbersAndTabs() throws {
        let statement = try BankStatements.csv(["Date\tDescription\tAmount\tBalance", "21/11/2026\tCOOP-1234 BASEL\t-1.234,50\t10.000,00"])
        #expect(statement.lines.map(\.amount) == [Decimal(string: "-1234.50")!])
        #expect(statement.closingBalance == 10_000)
    }

    @Test func rejectsFilesWithoutAStatement() {
        #expect(throws: StatementError.noColumns) { try BankStatements.csv(["Name;Phone", "Anna;079 123 45 67"]) }
        #expect(throws: StatementError.notRevolut) { try BankStatements.revolut("Some other bank") }
    }

    @Test func revolutKeepsTheChfPartWithDirectionFromTheBalance() throws {
        let statement = try BankStatements.revolut(Self.revolut)
        #expect(statement.lines.map(\.amount) == [250, Decimal(string: "-79.40")!, Decimal(string: "-105.10")!, Decimal(string: "-1.80")!])
        #expect(statement.lines[1].text == "Migros")
        #expect(statement.lines[1].date == Day(2026, 11, 2))
        #expect(statement.lines[3].text == "Transfer to Revolut Digital Assets Europe Ltd · Purchase of ETH")
        #expect(statement.closingBalance == Decimal(string: "563.70"))
        #expect(statement.iban == "LT000000000000000000")
        #expect(Set(statement.lines.map(\.reference)).count == 4)
    }

    @Test func theSameReferenceIsNeverImportedTwice() throws {
        let statement = try BankStatements.camt(Data(Self.camt053.utf8))
        let earlier = [EarlierEntry(text: "Novatec AG", category: "Salary", isIncome: true, date: Day(2026, 10, 25),
                                    bankReference: "20261125-0001")]
        let rows = StatementImport.rows(statement, earlier: earlier, ownIbans: [])
        #expect(rows[0].isDuplicate && !rows[0].isTicked)
        #expect(rows.dropFirst().allSatisfy { !$0.isDuplicate && $0.isTicked })
        // The same booking twice in one file comes in once.
        let doubled = BankStatement(iban: nil, closingBalance: nil, lines: [statement.lines[1], statement.lines[1]])
        #expect(StatementImport.rows(doubled, earlier: [], ownIbans: []).map(\.isDuplicate) == [false, true])
    }

    @Test func moneyToOwnAccountsIsATransfer() throws {
        let statement = try BankStatements.camt(Data(Self.camt053.utf8))
        let rows = StatementImport.rows(statement, earlier: [], ownIbans: ["CH56 0483 5012 3456 7800 9"])
        #expect(rows[4].isTransfer && rows[4].category.isEmpty)
        #expect(!rows[1].isTransfer)
    }

    @Test(arguments: [("MIGROS BASEL M-PARC", false, "Groceries"), ("SBB CFF FFS Mobile", false, "Transport"),
                      ("Helsana Versicherungen AG", false, "Health insurance"), ("Lohn November Novatec", true, "Salary"),
                      ("Kantonale Steuerverwaltung", false, "Taxes"), ("Kita Sonnenschein", false, "Childcare"),
                      ("Some shop", false, "Other")])
    func guessesCategories(text: String, isIncome: Bool, category: String) {
        #expect(CategoryGuesser.guess(text, isIncome: isIncome, earlier: []) == category)
    }

    @Test func categoriesComeFromEarlierEntriesFirst() {
        let earlier = [EarlierEntry(text: "Bäckerei Kult", category: "Groceries", isIncome: false, date: Day(2026, 10, 1)),
                       EarlierEntry(text: "Migros Basel", category: "Household", isIncome: false, date: Day(2026, 10, 2))]
        #expect(CategoryGuesser.guess("BAECKEREI KULT Basel 4058", isIncome: false, earlier: earlier) == "Groceries")
        #expect(CategoryGuesser.guess("MIGROS BASEL M-PARC", isIncome: false, earlier: earlier) == "Household")
    }
}
