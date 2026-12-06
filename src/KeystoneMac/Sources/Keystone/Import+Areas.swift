import Foundation
import SwiftData
import KeystoneKit

/// Bringing over the Earlier Keystone's other areas (insurance, documents, contracts, dates, warranties, goals,
/// tasks, notes, assets, retirement, health and work, appointments) into a Keystone that already has data.
/// It only adds what isn't here yet, matched by name and date, so nothing already here changes; files are copied.
extension AppModel {
    /// Rows of each earlier table that Keystone doesn't have yet. Children (asset values, statements, instalments)
    /// come with their parent and aren't listed.
    func missingAreas(in data: EarlierKeystone) -> [String: [EarlierRow]] {
        let people = earlierPeople(data)
        func person(_ row: EarlierRow) -> String { row.int("PersonId").flatMap { people[$0] } ?? "" }
        // Only members still here: one deleted moments ago can't even be read.
        let live = Set(fetch(Member.self).map(\.persistentModelID))
        func name(_ member: Member?) -> String {
            guard let member, live.contains(member.persistentModelID) else { return "" }
            return member.name
        }
        func missing<T: PersistentModel>(_ table: String, _ type: T.Type, here: (T) -> String, earlier: (EarlierRow) -> String) -> [EarlierRow] {
            // Two earlier things may look alike (a task done twice); only what's here already counts as found.
            let known = Set(fetch(type).map { Self.key(here($0)) })
            return data.rows(table).filter { !known.contains(Self.key(earlier($0))) }
        }
        var result: [String: [EarlierRow]] = [:]
        result["Documents"] = data.rows("Documents").filter { row in
            let hash = row.text("FileHash"), path = row.text("RelativePath")
            return !fetch(Document.self).contains {
                (!hash.isEmpty && $0.fileHash == hash) || (!path.isEmpty && $0.path == path)
                    || ($0.title == row.text("Title") && $0.date == row.day("Date"))
            }
        }
        result["Insurance"] = missing("Insurance", InsurancePolicy.self,
                                      here: { "\($0.insurer)|\($0.kind.rawValue)|\(name($0.member))" },
                                      earlier: { "\($0.text("Insurer"))|\(EarlierKeystone.rawValue($0.text("Kind")))|\(person($0))" })
        result["Contracts"] = missing("Contracts", Contract.self, here: { "\($0.provider)|\(name($0.member))" },
                                      earlier: { "\($0.text("Provider"))|\(person($0))" })
        result["ImportantDates"] = missing("ImportantDates", ImportantDate.self, here: { "\($0.title)|\($0.date.iso)" },
                                           earlier: { "\($0.text("Title"))|\($0.day("Date")?.iso ?? "")" })
        result["Warranties"] = missing("Warranties", Warranty.self, here: { "\($0.item)|\($0.purchased.iso)" },
                                       earlier: { "\($0.text("Item"))|\($0.day("PurchaseDate")?.iso ?? "")" })
        result["SavingsGoals"] = missing("SavingsGoals", SavingsGoal.self, here: \.name, earlier: { $0.text("Name") })
        result["Tasks"] = missing("Tasks", TaskItem.self, here: { "\($0.title)|\($0.due?.iso ?? "")" },
                                  earlier: { "\($0.text("Title"))|\($0.day("DueDate")?.iso ?? "")" })
        result["Notes"] = missing("Notes", Note.self, here: { "\($0.title)|\($0.body)" },
                                  earlier: { "\($0.text("Title"))|\($0.text("Body"))" })
        result["Assets"] = missing("Assets", Asset.self, here: \.name, earlier: { $0.text("Name") })
        result["PensionAccounts"] = missing("PensionAccounts", PensionAccount.self, here: { "\($0.name)|\($0.pillar.rawValue)" },
                                            earlier: { "\($0.text("Name"))|\(EarlierKeystone.rawValue($0.text("Pillar")))" })
        result["Medicines"] = missing("Medicines", Medicine.self, here: { "\($0.name)|\(name($0.member))" },
                                      earlier: { "\($0.text("Name"))|\(person($0))" })
        result["Employments"] = missing("Employments", Employment.self, here: { "\($0.employer)|\(name($0.member))" },
                                        earlier: { "\($0.text("Employer"))|\(person($0))" })
        result["SickLeaves"] = missing("SickLeaves", SickLeave.self, here: { "\($0.from.iso)|\(name($0.member))" },
                                       earlier: { "\($0.day("From")?.iso ?? "")|\(person($0))" })
        result["Appointments"] = missing("Appointments", Appointment.self, here: { "\($0.title)|\($0.start.timeIntervalSince1970)" },
                                         earlier: { "\($0.text("Title"))|\($0.date("Start")?.timeIntervalSince1970 ?? 0)" })
        return result.filter { !$0.value.isEmpty }
    }

    /// How many things Add What's Missing would bring in, debts included.
    func missingCount(in data: EarlierKeystone, debts: Bool = true, areas: Bool = true) -> Int {
        (debts ? missingDebts(in: data).count : 0)
            + (areas ? missingAreas(in: data).values.reduce(0) { $0 + $1.count } + profileFieldsMissing(in: data) : 0)
    }

    /// Adds everything the earlier app has that Keystone lacks, debts included, with one Undo.
    func addMissing(_ data: EarlierKeystone, debts: Bool = true, areas: Bool = true) {
        var added: [any PersistentModel] = []
        var undoSteps: [(AppModel) -> Void] = []
        var copied: [URL] = []
        if debts {
            settings.earlierDebtsAdded = true
            let next = (fetch(Debt.self).map(\.order).max() ?? -1) + 1
            for (offset, debt) in missingDebts(in: data).enumerated() { added.append(insertDebt(debt, order: next + offset)) }
        }
        if areas {
            settings.earlierAreasAdded = true
            copied = insertAreas(data, added: &added)
            undoSteps += fillProfiles(data)
        }
        save()
        showImport = false
        let count = added.count + undoSteps.count
        guard count > 0 else { return }
        if added.allSatisfy({ $0 is Debt }) && !added.isEmpty { show(.debts) }
        readTexts()
        registerUndo(String(localized: "Add from Earlier Keystone"),
                     notice: String(localized: "Brought over \(count) things from Earlier Keystone")) { model in
            for item in added where item.modelContext != nil && !item.isDeleted { model.context.delete(item) }
            for step in undoSteps { step(model) }
            for file in copied { try? FileManager.default.removeItem(at: file) }
            model.save()
        }
    }

    /// At launch, once: Keystone imported only members, accounts and entries before, so bring the rest over without
    /// anyone having to find the import. A thing deleted here afterwards doesn't come back.
    func addEarlierOnce() async {
        guard !isEmpty, Self.earlierURL != nil else { return }
        let needsAreas = !settings.earlierDebtsAdded || !settings.earlierAreasAdded
        let filesMissing = fetch(Document.self).contains { !$0.path.isEmpty && !filer.exists($0.path) }
        guard needsAreas || filesMissing, let data = try? await Self.readEarlier() else { return }
        guard needsAreas else {
            copyMissingEarlierFiles(data)
            return
        }
        // What was brought over once isn't brought again: a thing deleted here since stays deleted.
        let debts = !settings.earlierDebtsAdded, areas = !settings.earlierAreasAdded
        if missingCount(in: data, debts: debts, areas: areas) == 0 {
            settings.earlierDebtsAdded = true
            settings.earlierAreasAdded = true
            save()
        } else {
            addMissing(data, debts: debts, areas: areas)
        }
    }

    /// Files of brought-over documents that couldn't be copied yet (macOS may ask before Keystone reads a OneDrive
    /// folder): tried again at each launch, and their text read once they are here.
    func copyMissingEarlierFiles(_ data: EarlierKeystone) {
        guard let from = earlierDocumentsRoot(data) else { return }
        let earlierPaths = Set(data.rows("Documents").map { $0.text("RelativePath").replacingOccurrences(of: "\\", with: "/") })
        var copied = 0
        for document in fetch(Document.self) where earlierPaths.contains(document.path) && !filer.exists(document.path) {
            guard copy(document.path, from: from) != nil else { continue }
            document.text = ""
            document.textRead = false
            copied += 1
        }
        guard copied > 0 else { return }
        save()
        readTexts()
    }

    // MARK: - Inserting

    /// Inserts the missing rows of every area; returns the files it copied into the documents folder.
    func insertAreas(_ data: EarlierKeystone, added: inout [any PersistentModel]) -> [URL] {
        let missing = missingAreas(in: data)
        let rows = { (table: String) in missing[table] ?? [] }
        let people = earlierPeople(data)
        let members = fetch(Member.self)
        func member(_ row: EarlierRow) -> Member? {
            guard let name = row.int("PersonId").flatMap({ people[$0] }) else { return nil }
            return members.first { Self.key($0.name) == Self.key(name) }
        }
        func track<T: PersistentModel>(_ item: T) -> T {
            context.insert(item)
            added.append(item)
            return item
        }

        // Documents first: policies, warranties and statements point at them.
        var documents: [Int: Document] = [:]
        for document in fetch(Document.self) where !document.fileHash.isEmpty {
            if let id = data.rows("Documents").first(where: { $0.text("FileHash") == document.fileHash })?.int("Id") {
                documents[id] = document
            }
        }
        var copied: [URL] = []
        let from = earlierDocumentsRoot(data)
        for row in rows("Documents") {
            let document = track(Document(title: row.text("Title"),
                                          kind: DocumentKind(rawValue: EarlierKeystone.rawValue(row.text("Kind"))) ?? .other,
                                          date: row.day("Date") ?? row.day("AddedAt") ?? .today))
            document.sender = row.text("Sender")
            document.member = member(row)
            document.amount = row.decimal("Amount")
            document.dueDate = row.day("DueDate")
            document.paidOn = row.day("PaidOn")
            document.notes = row.text("Notes")
            document.path = row.text("RelativePath").replacingOccurrences(of: "\\", with: "/")
            document.fileHash = row.text("FileHash")
            document.paymentIban = row.text("PaymentIban")
            document.paymentReference = row.text("PaymentReference")
            document.section = PaperSection(rawValue: EarlierKeystone.rawValue(row.text("Section"), renamed: EarlierKeystone.sections)) ?? .auto
            document.createdAt = row.date("AddedAt") ?? .now
            document.expense = entry(earlierID: row.int("TransactionId"), in: data)
            for part in data.rows("BillInstalments") where part.int("DocumentId") == row.int("Id") {
                let instalment = Instalment(dueDate: part.day("DueDate") ?? document.date, amount: part.decimal("Amount") ?? 0)
                instalment.paidOn = part.day("PaidOn")
                instalment.expense = entry(earlierID: part.int("TransactionId"), in: data)
                context.insert(instalment)
                instalment.document = document
            }
            if let id = row.int("Id") { documents[id] = document }
            if let from, !document.path.isEmpty, let file = copy(document.path, from: from) { copied.append(file) }
        }
        func paper(_ row: EarlierRow) -> Document? { row.int("DocumentId").flatMap { documents[$0] } }

        for row in rows("Insurance") {
            let policy = track(InsurancePolicy(insurer: row.text("Insurer"),
                                               kind: InsuranceKind(rawValue: EarlierKeystone.rawValue(row.text("Kind"))) ?? .other))
            policy.member = member(row)
            policy.policyNumber = row.text("PolicyNumber")
            policy.premium = row.decimal("Premium") ?? 0
            policy.premiumRecurrence = EarlierKeystone.recurrence(row.text("PremiumRecurrence"))
            policy.termEnd = row.day("ContractEnd")
            policy.renews = row.bool("RenewsAutomatically")
            policy.noticeMonths = row.int("NoticeMonths") ?? 3
            policy.deductible = row.decimal("Deductible")
            policy.notes = row.text("Notes")
            policy.paper = paper(row)
            policy.order = row.int("SortOrder") ?? 0
        }
        for row in rows("Contracts") {
            let contract = track(Contract(provider: row.text("Provider"), kind: ContractKind(
                rawValue: EarlierKeystone.rawValue(row.text("Kind"), renamed: EarlierKeystone.contractKinds)) ?? .other))
            contract.member = member(row)
            contract.customerNumber = row.text("CustomerNumber")
            contract.cost = row.decimal("Cost") ?? 0
            contract.costRecurrence = EarlierKeystone.recurrence(row.text("CostRecurrence"))
            contract.termEnd = row.day("ContractEnd")
            contract.renews = row.bool("RenewsAutomatically")
            contract.noticeMonths = row.int("NoticeMonths") ?? 1
            contract.notes = row.text("Notes")
            contract.order = row.int("SortOrder") ?? 0
        }
        for row in rows("ImportantDates") {
            let date = track(ImportantDate(title: row.text("Title"), kind: ImportantDateKind(
                rawValue: EarlierKeystone.rawValue(row.text("Kind"), renamed: EarlierKeystone.dateKinds)) ?? .other,
                                           date: row.day("Date") ?? .today))
            date.member = member(row)
            date.repeatMonths = row.int("RepeatMonths") ?? 0
            date.leadDays = row.int("RemindDaysBefore") ?? 14
            date.notes = row.text("Notes")
        }
        for row in rows("Warranties") {
            let warranty = track(Warranty(item: row.text("Item"), purchased: row.day("PurchaseDate") ?? .today))
            warranty.store = row.text("Store")
            warranty.member = member(row)
            warranty.price = row.decimal("Price") ?? 0
            warranty.months = row.int("Months") ?? 24
            warranty.receipt = paper(row)
            warranty.notes = row.text("Notes")
        }
        let accounts = Dictionary(data.accounts.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        for row in rows("SavingsGoals") {
            let goal = track(SavingsGoal(name: row.text("Name"), target: row.decimal("Target") ?? 0))
            goal.targetDate = row.day("TargetDate")
            goal.account = row.int("AccountId").flatMap { accounts[$0] }.flatMap { name in self.accounts.first { $0.name == name } }
            goal.saved = row.decimal("Saved") ?? 0
            goal.order = row.int("SortOrder") ?? 0
            goal.createdAt = row.date("CreatedAt") ?? .now
        }
        for row in rows("Tasks") {
            let task = track(TaskItem(title: row.text("Title"), due: row.day("DueDate")))
            task.notes = row.text("Notes")
            task.member = member(row)
            task.completedOn = row.day("CompletedOn")
            task.repeatRule = TaskRepeat(rawValue: EarlierKeystone.rawValue(row.text("Repeat"))) ?? .never
            task.order = row.int("SortOrder") ?? 0
            task.createdAt = row.date("CreatedAt") ?? .now
        }
        for row in rows("Notes") {
            let note = track(Note(title: row.text("Title"), body: row.text("Body"), project: row.text("Project")))
            note.isPinned = row.bool("IsPinned")
            note.createdAt = row.date("CreatedAt") ?? .now
            note.updatedAt = row.date("UpdatedAt") ?? note.createdAt
        }
        for row in rows("Assets") {
            let asset = track(Asset(name: row.text("Name"), kind: AssetKind(
                rawValue: EarlierKeystone.rawValue(row.text("Kind"), renamed: EarlierKeystone.assetKinds)) ?? .other))
            asset.member = member(row)
            asset.institution = row.text("Institution")
            asset.symbol = row.text("Symbol")
            asset.lastPrice = row.decimal("LastPrice")
            asset.lastPriceCHF = row.decimal("LastPriceChf")
            asset.priceCurrency = row.text("PriceCurrency")
            asset.priceUpdatedAt = row.date("PriceUpdatedAt")
            asset.soldOn = row.day("SoldOn")
            asset.notes = row.text("Notes")
            asset.order = row.int("SortOrder") ?? 0
            for line in data.rows("AssetValues") where line.int("AssetId") == row.int("Id") {
                guard let day = line.day("Date") else { continue }
                let value = AssetValue(date: day, value: line.decimal("Value") ?? 0)
                value.note = line.text("Note")
                context.insert(value)
                value.asset = asset
            }
            for line in data.rows("AssetUnits") where line.int("AssetId") == row.int("Id") {
                guard let day = line.day("Date") else { continue }
                let units = AssetUnit(date: day, units: line.decimal("Units") ?? 0)
                units.note = line.text("Note")
                context.insert(units)
                units.asset = asset
            }
        }
        for (index, row) in rows("PensionAccounts").enumerated() {
            let account = track(PensionAccount(name: row.text("Name"),
                                               pillar: PensionPillar(rawValue: EarlierKeystone.rawValue(row.text("Pillar"))) ?? .pillar3a))
            account.member = member(row)
            account.notes = row.text("Notes")
            account.order = index
            for line in data.rows("PensionStatements") where line.int("AccountId") == row.int("Id") {
                guard let day = line.day("Date") else { continue }
                let statement = PensionStatement(date: day, balance: line.decimal("Balance") ?? 0)
                statement.paidIn = line.decimal("PaidIn")
                statement.projectedCapital = line.decimal("ProjectedCapital")
                statement.projectedPension = line.decimal("ProjectedPension")
                statement.buyInPotential = line.decimal("BuyInPotential")
                statement.document = paper(line)
                context.insert(statement)
                statement.account = account
            }
        }
        for row in rows("Medicines") {
            let medicine = track(Medicine(name: row.text("Name")))
            medicine.member = member(row)
            medicine.strength = row.text("Strength")
            medicine.dose = row.decimal("Dose") ?? 1
            medicine.unit = row.text("Unit")
            medicine.morning = row.bool("Morning")
            medicine.noon = row.bool("Noon")
            medicine.evening = row.bool("Evening")
            medicine.night = row.bool("Night")
            medicine.asNeeded = row.bool("AsNeeded")
            medicine.reason = row.text("Reason")
            medicine.prescribedBy = row.text("PrescribedBy")
            medicine.startedOn = row.day("StartedOn")
            medicine.endsOn = row.day("EndsOn")
            medicine.stock = row.decimal("Stock")
            medicine.countedOn = row.day("CountedOn")
            medicine.packSize = row.decimal("PackSize")
            medicine.prescriptionUntil = row.day("PrescriptionUntil")
            medicine.notes = row.text("Notes")
        }
        var jobs: [Int: Employment] = [:]
        for row in rows("Employments") {
            let job = track(Employment(employer: row.text("Employer")))
            job.member = member(row)
            job.role = row.text("Role")
            job.workload = row.int("Workload") ?? 100
            job.startedOn = row.day("StartedOn")
            job.endedOn = row.day("EndedOn")
            job.phone = row.text("Phone")
            job.managerName = row.text("ManagerName")
            job.managerPhone = row.text("ManagerPhone")
            job.managerEmail = row.text("ManagerEmail")
            job.hrName = row.text("HrName")
            job.hrPhone = row.text("HrPhone")
            job.hrEmail = row.text("HrEmail")
            job.reportBy = SickReportChannel(rawValue: EarlierKeystone.rawValue(row.text("ReportBy"))) ?? .phone
            job.reportBeforeMinutes = row.minutes("ReportBefore")
            job.certificateFromDay = row.int("CertificateFromDay") ?? 3
            job.sickPayInsurer = row.text("SickPayInsurer")
            job.accidentInsurer = row.text("AccidentInsurer")
            job.notes = row.text("Notes")
            if let id = row.int("Id") { jobs[id] = job }
        }
        for row in rows("SickLeaves") {
            let leave = track(SickLeave(from: row.day("From") ?? .today))
            leave.member = member(row)
            leave.job = row.int("EmploymentId").flatMap { jobs[$0] }
            leave.to = row.day("To")
            leave.isAccident = row.bool("IsAccident")
            leave.reason = row.text("Reason")
            leave.informed = row.bool("Informed")
            leave.certificateSent = row.bool("CertificateSent")
            leave.notes = row.text("Notes")
        }
        for row in rows("Appointments") {
            let start = row.date("Start") ?? .now
            let appointment = track(Appointment(title: row.text("Title"), start: start, end: row.date("End") ?? start,
                                                isAllDay: row.bool("IsAllDay")))
            appointment.place = row.text("Location")
            appointment.notes = row.text("Notes")
            appointment.member = member(row)
            appointment.remindMinutesBefore = row.int("RemindMinutesBefore")
            appointment.createdAt = row.date("CreatedAt") ?? .now
            appointment.updatedAt = row.date("UpdatedAt") ?? appointment.createdAt
            // The same Calendar event, so a sync with that calendar matches it instead of making a second one.
            appointment.calendarID = row.optionalText("CalendarId")
            appointment.calendarEventKey = row.optionalText("CalendarEventKey")
            appointment.syncedAt = row.date("SyncedAt")
        }
        return copied
    }

    // MARK: - Members' details

    private static let profileFields: [(ReferenceWritableKeyPath<Member, String>, (EarlierRow) -> String)] = [
        (\.phone, { $0.text("Phone") }),
        (\.email, { $0.text("Email") }),
        (\.ahvNumber, { $0.text("AhvNumber") }),
        (\.bloodType, { $0.text("BloodType") }),
        (\.allergies, { $0.text("Allergies") }),
        (\.conditions, { $0.text("Conditions") }),
        (\.familyDoctor, { [$0.text("DoctorName"), $0.text("DoctorPhone")].filter { !$0.isEmpty }.joined(separator: ", ") }),
        (\.emergencyContact, { row in
            let name = [row.text("EmergencyName"), row.text("EmergencyRelation").isEmpty ? "" : "(\(row.text("EmergencyRelation")))"]
                .filter { !$0.isEmpty }.joined(separator: " ")
            return [name, row.text("EmergencyPhone")].filter { !$0.isEmpty }.joined(separator: ", ")
        }),
    ]

    /// Each member's empty contact and health fields the earlier app had filled.
    private func profileGaps(in data: EarlierKeystone) -> [(Member, ReferenceWritableKeyPath<Member, String>, String)] {
        let members = fetch(Member.self)
        var gaps: [(Member, ReferenceWritableKeyPath<Member, String>, String)] = []
        for row in data.rows("People") {
            guard let member = members.first(where: { Self.key($0.name) == Self.key(row.text("Name")) }) else { continue }
            for (field, value) in Self.profileFields {
                let earlier = value(row)
                if member[keyPath: field].trimmingCharacters(in: .whitespaces).isEmpty && !earlier.isEmpty {
                    gaps.append((member, field, earlier))
                }
            }
        }
        return gaps
    }

    func profileFieldsMissing(in data: EarlierKeystone) -> Int { profileGaps(in: data).count }

    /// Fills the gaps; returns how to empty them again.
    func fillProfiles(_ data: EarlierKeystone) -> [(AppModel) -> Void] {
        profileGaps(in: data).map { member, field, value in
            member[keyPath: field] = value
            return { _ in if member.modelContext != nil && !member.isDeleted { member[keyPath: field] = "" } }
        }
    }

    // MARK: - Helpers

    private static func key(_ text: String) -> String { text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }

    /// Earlier member ids to names.
    private func earlierPeople(_ data: EarlierKeystone) -> [Int: String] {
        Dictionary(data.members.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
    }

    /// The entry here that an earlier entry became: same text, amount, date and kind.
    private func entry(earlierID: Int?, in data: EarlierKeystone) -> Entry? {
        guard let earlierID, let earlier = data.entries.first(where: { $0.id == earlierID }) else { return nil }
        return fetch(Entry.self).first {
            $0.summary == earlier.description && $0.amount == earlier.amount && $0.date == earlier.date && $0.kind == earlier.kind
        }
    }

    /// Where the earlier app filed its documents. Test runs only see APP_EARLIER_DOCS, never a real folder.
    private func earlierDocumentsRoot(_ data: EarlierKeystone) -> URL? {
        if let path = ProcessInfo.processInfo.environment["APP_EARLIER_DOCS"], !path.isEmpty { return URL(fileURLWithPath: path) }
        if Store.isOverridden { return nil }
        if let folder = data.rows("Settings").first?.optionalText("DocumentsFolder") { return URL(fileURLWithPath: folder) }
        return URL.documentsDirectory.appending(path: "Keystone")
    }

    /// Copies one file into Keystone's documents folder at the same place; the earlier file stays as it is.
    /// Returns the new file, or nil when there was nothing to copy or the same place already has a file.
    private func copy(_ path: String, from root: URL) -> URL? {
        let source = root.appending(path: path), target = filer.url(path)
        let fm = FileManager.default
        guard fm.fileExists(atPath: source.path), !fm.fileExists(atPath: target.path) else { return nil }
        try? fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        return (try? fm.copyItem(at: source, to: target)) != nil ? target : nil
    }
}
