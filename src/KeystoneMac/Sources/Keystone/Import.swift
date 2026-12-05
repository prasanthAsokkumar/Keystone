import Foundation
import SwiftData
import KeystoneKit

/// Bringing in the Earlier Keystone's data (S-008). The earlier database is only read, from a copy.
extension AppModel {
    /// Where the Earlier Keystone's database is. Test and snapshot runs only ever see APP_EARLIER_DB,
    /// so they never read the real one.
    static var earlierURL: URL? {
        if let path = ProcessInfo.processInfo.environment["APP_EARLIER_DB"], !path.isEmpty {
            return URL(fileURLWithPath: path)
        }
        return Store.isOverridden ? nil : EarlierKeystone.defaultURL
    }

    var isEmpty: Bool {
        ((try? context.fetchCount(FetchDescriptor<Account>())) ?? 0) == 0
            && ((try? context.fetchCount(FetchDescriptor<Entry>())) ?? 0) == 0
    }

    /// On first launch, offer the import once when an earlier database is there and Keystone is empty.
    func offerImportIfFirstLaunch() {
        guard !settings.importOffered, isEmpty, let url = Self.earlierURL,
              FileManager.default.fileExists(atPath: url.path) else { return }
        showImport = true
    }

    /// Reads the earlier database off the main thread.
    nonisolated static func readEarlier() async throws -> EarlierKeystone {
        guard let url = await MainActor.run(body: { earlierURL }) else { throw EarlierKeystone.Failure.notFound }
        return try await Task.detached { try EarlierKeystone.read(from: url) }.value
    }

    /// Copies members, accounts and entries in. Anything already in Keystone is replaced, so importing
    /// again from Settings gives the same result instead of doubles.
    func importEarlier(_ data: EarlierKeystone) {
        for entry in fetch(Entry.self) { context.delete(entry) }
        for account in fetch(Account.self) { context.delete(account) }
        for member in fetch(Member.self) { context.delete(member) }

        var members: [Int: Member] = [:]
        for earlier in data.members {
            let member = Member(name: earlier.name, birthDate: earlier.birthDate)
            context.insert(member)
            members[earlier.id] = member
        }
        var accounts: [Int: Account] = [:]
        for (index, earlier) in data.accounts.enumerated() {
            let account = Account(name: earlier.name, kind: earlier.kind, iban: earlier.iban,
                                  openingBalance: earlier.openingBalance, overdraftLimit: earlier.overdraftLimit, order: index)
            context.insert(account)
            accounts[earlier.id] = account
        }
        for earlier in data.entries {
            let entry = Entry(summary: earlier.description, category: earlier.category, amount: earlier.amount,
                              kind: earlier.kind, recurrence: earlier.recurrence, date: earlier.date, endDate: earlier.endDate,
                              account: earlier.accountID.flatMap { accounts[$0] },
                              toAccount: earlier.toAccountID.flatMap { accounts[$0] },
                              member: earlier.memberID.flatMap { members[$0] })
            entry.changes = earlier.changes.map { TimeChange(date: $0.key, amount: $0.value) }.sorted { $0.date < $1.date }
            entry.bankReference = data.bankReferences[earlier.id]
            context.insert(entry)
        }
        settings.financialYearStartMonth = data.financialYearStartMonth
        settings.importOffered = true
        save()
        sidebar = .overview
        notice = Notice(text: String(localized: "Imported from Earlier Keystone"))
    }

    func declineImport() {
        settings.importOffered = true
        save()
        showImport = false
    }
}
