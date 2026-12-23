import AppKit
import IOKit.pwr_mgt
import KeystoneKit
import SwiftUI
import WidgetKit

/// Screenshot mode for agents.
///   APP_STORE=/tmp/test.store APP_SNAPSHOT=/tmp/shots ~/Applications/Keystone.app/Contents/MacOS/Keystone
/// writes <page>-light.png and <page>-dark.png for every sidebar page, and
/// settings-<tab>-light.png and settings-<tab>-dark.png for every Settings tab, then quits.
/// Each PNG gets a <page>-<mode>-layout.json with the grid probes (tools/check-layout.swift).
/// APP_SNAPSHOT_PAGES=all,starred limits the pages. Add "settings" to include Settings.
/// Add APP_ACCENT=<id> to see the pages in another accent.
enum Snapshot {
    static func runIfRequested(model: AppModel, openSettings: OpenSettingsAction) {
        let env = ProcessInfo.processInfo.environment
        guard let dir = env["APP_SNAPSHOT"], !dir.isEmpty else { return }
        // Snapshots never run against the real database.
        guard Store.isOverridden else {
            print("SNAPSHOT refused: set APP_STORE to a file in /tmp")
            NSApp.terminate(nil)
            return
        }
        let only = env["APP_SNAPSHOT_PAGES"].map { Set($0.split(separator: ",").map(String.init)) }
        Task {
            // A sleeping display gives screencapture nothing. Declaring user
            // activity wakes it; the assertion keeps it on until the run quits.
            var activity: IOPMAssertionID = 0
            IOPMAssertionDeclareUserActivity("Snapshots" as CFString, kIOPMUserActiveLocal, &activity)
            var awake: IOPMAssertionID = 0
            IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                                        IOPMAssertionLevel(kIOPMAssertionLevelOn), "Snapshots" as CFString, &awake)
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try? await Task.sleep(for: .seconds(1.5))
            for mode in ["light", "dark"] {
                NSApp.appearance = NSAppearance(named: mode == "light" ? .aqua : .darkAqua)
                for page in SidebarItem.allCases where only?.contains(page.rawValue) ?? true {
                    model.sidebar = page
                    try? await Task.sleep(for: .seconds(0.8))
                    capture(to: "\(dir)/\(page.rawValue)-\(mode).png")
                }
            }
            // S-078: Ways to Pay Less Tax as a whole, in a window of its own, with two deductions entered ("taxSavings").
            for mode in ["light", "dark"] where only == nil || only?.contains("taxSavings") == true {
                let kept = model.settings.taxExtras
                model.setTaxExtra(1_440, .commuting, for: model.taxYear)
                model.setTaxExtra(3_200, .meals, for: model.taxYear)
                model.setTaxExtra(300, .parties, for: model.taxYear)
                await captureCard(TaxSavingsCard(year: model.taxYear), "taxSavings", mode, model, to: dir)
                model.settings.taxExtras = kept
            }
            // Cards further down their page, as a whole: medical bills (S-080) and what may be owed to the household (S-081).
            for mode in ["light", "dark"] {
                if only?.contains("claims") ?? true { await captureCard(ClaimsCard(), "claims", mode, model, to: dir) }
                if only?.contains("documents") ?? true {
                    for (name, filter) in [("documents-filtered", DocumentFilter(member: model.members.first?.name, status: .toPay)), ("documents-one", DocumentFilter(text: "IWB", status: .toPay))] {
                        await captureCard(DocumentsPage(filter: filter).frame(height: Layout.popoverListHeight), name, mode, model, to: dir)
                    }
                }
                if only?.contains("shopping") ?? true, let sofa = model.shoppingItems.first(where: { $0.price != nil }) {
                    await captureCard(ShoppingForm(item: sofa), "shopping-form", mode, model, to: dir)
                }
                if only?.contains("spending") ?? true {
                    for period in SpendingPeriod.allCases {
                        await captureCard(SpendingCard(ledger: model.ledger(), period: period), "spending-\(period.rawValue)", mode, model, to: dir)
                    }
                }
                if only?.contains("spending") ?? true {
                    let days = SpendingPeriod.year.days(today: .today), records = model.ledger().records
                    let groups = SpendingSplit.categories(records, from: days.from, to: days.to).map(SpendingItems(records: records, from: days.from, to: days.to).of)
                    if let most = groups.max(by: { $0.payments.count < $1.payments.count }) {
                        await captureCard(SpendingDetails(title: most.category.title, amount: most.category.amount, groups: [most]), "spending-items", mode, model, to: dir)
                    }
                    await captureCard(SpendingDetails(title: "All", amount: groups.reduce(0) { $0 + $1.category.amount }, groups: groups), "spending-groups", mode, model, to: dir)
                    NSApp.appearance = NSAppearance(named: mode == "light" ? .aqua : .darkAqua)
                    let tab = model.transactionsTab
                    model.sidebar = .transactions
                    model.transactionsTab = .year
                    try? await Task.sleep(for: .seconds(0.8))
                    capture(to: "\(dir)/spending-tab-\(mode).png")
                    model.transactionsTab = tab
                }
                if only?.contains("deductible") ?? true {
                    let basics = model.policies.filter { $0.kind == .healthBasic }
                    let kept = basics.map(\.expectedCosts)
                    if basics.count > 1 { (basics[0].expectedCosts, basics[1].expectedCosts) = (600, 4_500) }
                    await captureCard(DeductibleCard(openFirst: true), "deductible", mode, model, to: dir)
                    for (policy, costs) in zip(basics, kept) { policy.expectedCosts = costs }
                }
                if only?.contains("payoff") ?? true {
                    model.settings.payoffExtra = 300
                    if let payoff = model.payoffPlan(for: model.debts) { await captureCard(PayoffCard(payoff: payoff), "payoff", mode, model, to: dir) }
                    model.settings.payoffExtra = 0
                    if let payoff = model.payoffPlan(for: model.debts) { await captureCard(PayoffCard(payoff: payoff), "payoff-start", mode, model, to: dir) }
                }
                if only?.contains("entitlements") ?? true { await captureCard(EntitlementsCard(), "entitlements", mode, model, to: dir) }
            }
            // S-083: Retire Early as a whole, with a goal and a change being tried ("retireEarly").
            for mode in ["light", "dark"] where only == nil || only?.contains("retireEarly") == true {
                model.settings.earlyGoalYear = Day.today.year + 15
                model.earlyTrial = .init(spendLess: 500, earnMore: 300)
                await captureCard(RetireEarlyContent(page: model.earlyRetirement()), "retireEarly", mode, model, to: dir)
                NSApp.appearance = NSAppearance(named: mode == "light" ? .aqua : .darkAqua)
                model.show(.retireEarly)
                try? await Task.sleep(for: .seconds(0.8))
                capture(to: "\(dir)/retireEarly-page-\(mode).png")
                model.settings.earlyGoalYear = 0
                model.earlyTrial = .init()
            }
            // S-051: the lock screen ("locked").
            for mode in ["light", "dark"] where only == nil || only?.contains("locked") == true {
                NSApp.appearance = NSAppearance(named: mode == "light" ? .aqua : .darkAqua)
                model.sidebar = .overview
                model.settings.lockOn = true
                model.lock()
                try? await Task.sleep(for: .seconds(1))
                capture(to: "\(dir)/locked-\(mode).png")
                model.isLocked = false
                model.settings.lockOn = false
            }
            // S-071: the sign-in screen, and a member's own view of every place open to them ("access").
            for mode in ["light", "dark"] where only == nil || only?.contains("access") == true {
                NSApp.appearance = NSAppearance(named: mode == "light" ? .aqua : .darkAqua)
                guard let anna = model.members.first(where: { $0.name == "Anna Meier" }) else { continue }
                model.setCode("made-up code", of: anna)
                model.settings.signInsOn = true
                model.lock()
                try? await Task.sleep(for: .seconds(1))
                capture(to: "\(dir)/access-signin-\(mode).png")
                model.begin(anna)
                for page in SidebarItem.allCases where model.isOpen(page) {
                    model.sidebar = page
                    try? await Task.sleep(for: .seconds(0.8))
                    capture(to: "\(dir)/access-\(page.rawValue)-\(mode).png")
                }
                model.newEntry()
                try? await Task.sleep(for: .seconds(0.8))
                capture(to: "\(dir)/access-form-\(mode).png")
                model.begin(nil)
                model.settings.signInsOn = false
            }
            // S-046: search everything, as in reference 48 ("search").
            for mode in ["light", "dark"] where only == nil || only?.contains("search") == true {
                NSApp.appearance = NSAppearance(named: mode == "light" ? .aqua : .darkAqua)
                model.sidebar = .overview
                model.searchText = "insurance"
                try? await Task.sleep(for: .seconds(1.5))
                capture(to: "\(dir)/search-\(mode).png")
                model.clearSearch()
            }
            // S-082: Debts with the names shown; they are hidden at first ("debtNames").
            for mode in ["light", "dark"] where only == nil || only?.contains("debtNames") == true {
                NSApp.appearance = NSAppearance(named: mode == "light" ? .aqua : .darkAqua)
                model.sidebar = .debts
                model.toggleDebtNames()
                try? await Task.sleep(for: .seconds(0.8))
                capture(to: "\(dir)/debts-names-\(mode).png")
                model.toggleDebtNames()
            }
            // S-064: the desktop widget in its three sizes, from the seed's summary ("widget").
            if only == nil || only?.contains("widget") == true {
                model.writeWidget()
                for mode in ["light", "dark"] { renderWidgets(model.widgetData(), dark: mode == "dark", to: "\(dir)/widget-\(mode).png") }
            }
            // S-066, S-067: the second tab of Handle It, the letter sheet before and after sending ("handleIt").
            for mode in ["light", "dark"] where only == nil || only?.contains("handleIt") == true {
                NSApp.appearance = NSAppearance(named: mode == "light" ? .aqua : .darkAqua)
                model.show(.moneyFound)
                try? await Task.sleep(for: .seconds(0.8))
                capture(to: "\(dir)/handleIt-moneyFound-\(mode).png")
                model.show(.cases)
                try? await Task.sleep(for: .seconds(0.8))
                capture(to: "\(dir)/handleIt-cases-\(mode).png")
                if let policy = model.policies.first(where: { $0.kind == .householdLiability }) { model.cancel(policy) }
                model.caseSheet?.recipientAddress = "Musterstrasse 1\n3001 Bern"
                try? await Task.sleep(for: .seconds(1))
                capture(to: "\(dir)/form-case-\(mode).png", window: NSApp.windows.first { $0.isSheet && $0.isVisible })
                if mode == "light", let draft = model.caseSheet {
                    try? model.letterPDF(draft).write(to: URL(fileURLWithPath: "\(dir)/letter.pdf"))
                }
                model.caseSheet = nil
                try? await Task.sleep(for: .seconds(0.5))
                if let sent = model.handledCases.first(where: { $0.isOpen && $0.sentOn != nil }) { model.open(sent) }
                try? await Task.sleep(for: .seconds(1))
                capture(to: "\(dir)/form-case-sent-\(mode).png", window: NSApp.windows.first { $0.isSheet && $0.isVisible })
                model.caseSheet = nil
                try? await Task.sleep(for: .seconds(0.5))
            }
            // Each Transactions tab, then the entry form and the sheets ("forms").
            for mode in ["light", "dark"] where only == nil || only?.contains("forms") == true {
                NSApp.appearance = NSAppearance(named: mode == "light" ? .aqua : .darkAqua)
                model.sidebar = .transactions
                for tab in TransactionsTab.allCases {
                    model.transactionsTab = tab
                    try? await Task.sleep(for: .seconds(0.8))
                    capture(to: "\(dir)/transactions-\(tab.rawValue)-\(mode).png")
                }
                // The Year tab's PDF summary, to look at next to the snapshots.
                try? model.yearPDF(model.yearReport()).write(to: URL(fileURLWithPath: "\(dir)/year-summary.pdf"))
                model.transactionsTab = .expenses
                model.newEntry()
                try? await Task.sleep(for: .seconds(0.8))
                capture(to: "\(dir)/form-entry-\(mode).png")
                model.entryForm?.recurrence = .monthly
                model.entryForm?.hasEnd = true
                model.entryForm?.amountText = "110"
                model.entryForm?.endDate = Date.now.addingTimeInterval(86_400 * 365)
                try? await Task.sleep(for: .seconds(0.8))
                capture(to: "\(dir)/form-entry-recurring-\(mode).png")
                if let entry = model.fetch(Entry.self).first(where: { $0.summary == "Groceries" }) {
                    model.edit(entry)
                    try? await Task.sleep(for: .seconds(0.8))
                    capture(to: "\(dir)/form-entry-edit-\(mode).png")
                }
                model.entryForm = nil
                model.newAccount()
                try? await Task.sleep(for: .seconds(0.8))
                capture(to: "\(dir)/form-account-\(mode).png", window: NSApp.windows.first { $0.isSheet && $0.isVisible })
                model.accountSheet = nil
                try? await forms(model, dir: dir, mode: mode)
                model.closeForms()
                model.sidebar = .overview
            }
            if only == nil || only?.contains("settings") == true {
                let main = NSApp.windows.first { $0.canBecomeMain && !$0.isSheet }
                openSettings()
                try? await Task.sleep(for: .seconds(1))
                for mode in ["light", "dark"] {
                    NSApp.appearance = NSAppearance(named: mode == "light" ? .aqua : .darkAqua)
                    for tab in SettingsTab.allCases {
                        model.settingsTab = tab
                        try? await Task.sleep(for: .seconds(0.8))
                        let settings = NSApp.windows.first { $0.isVisible && $0 !== main && !$0.isSheet }
                        capture(to: "\(dir)/settings-\(tab.rawValue)-\(mode).png", window: settings)
                    }
                }
            }
            // S-072: a paired phone in Settings, and the code for the next one ("phones").
            if only == nil || only?.contains("phones") == true { await phones(model, dir: dir, openSettings: { openSettings() }) }
            print("SNAPSHOT done \(dir)")
            // An open sheet refuses terminate, and the run would wait forever.
            for window in NSApp.windows { if let sheet = window.attachedSheet { window.endSheet(sheet) } }
            NSApp.terminate(nil)
        }
    }

    private static func phones(_ model: AppModel, dir: String, openSettings: () -> Void) async {
        let main = NSApp.windows.first { $0.canBecomeMain && !$0.isSheet }
        let phone = PhoneDevice(name: "iPhone", isOwners: true, person: "")
        phone.lastSync = .now
        model.context.insert(phone)
        model.settingsTab = .access
        openSettings()
        for mode in ["light", "dark"] {
            NSApp.appearance = NSAppearance(named: mode == "light" ? .aqua : .darkAqua)
            try? await Task.sleep(for: .seconds(1))
            capture(to: "\(dir)/phones-\(mode).png", window: NSApp.windows.first { $0.isVisible && $0 !== main && !$0.isSheet })
            // The sidebar's bottom by itself: without Screen Recording a whole sidebar comes out blank.
            let bar = NSWindow(contentRect: NSRect(x: 200, y: 200, width: Layout.sidebarIdeal, height: 80), styleMask: [.titled], backing: .buffered, defer: false)
            bar.isReleasedWhenClosed = false
            bar.contentView = NSHostingView(rootView: SidebarFooter().themed().environment(model).modelContainer(model.container))
            bar.orderFront(nil)
            try? await Task.sleep(for: .seconds(1))
            capture(to: "\(dir)/phones-sidebar-\(mode).png", window: bar)
            bar.close()
            model.phoneSignIn = .settings
            try? await Task.sleep(for: .seconds(1))
            capture(to: "\(dir)/phones-who-\(mode).png", window: NSApp.windows.first { $0.isSheet && $0.isVisible })
            model.phonePairing = PhonePairing(person: nil, code: PairingCode(service: "Keystone-sample"), until: .now.addingTimeInterval(PairingCode.lifetime))
            try? await Task.sleep(for: .seconds(1))
            capture(to: "\(dir)/phones-code-\(mode).png", window: NSApp.windows.first { $0.isSheet && $0.isVisible })
            model.phonePairing = nil
            model.phoneSignIn = nil
            try? await Task.sleep(for: .seconds(0.5))
        }
        model.context.delete(phone)
    }

    /// M2's forms in the inspector: one capture each.
    private static func forms(_ model: AppModel, dir: String, mode: String) async throws {
        let scan = FileManager.default.temporaryDirectory.appending(path: "Rechnung Zahnarzt.pdf")
        try? Data("snapshot".utf8).write(to: scan)
        model.newDocument(file: scan)
        model.documentForm?.amountText = "340"
        model.documentForm?.hasDue = true
        try await Task.sleep(for: .seconds(0.8))
        capture(to: "\(dir)/form-document-\(mode).png")
        if let taxBill = model.fetch(Document.self).first(where: { $0.hasInstalments }) {
            model.edit(taxBill)
            try await Task.sleep(for: .seconds(0.8))
            capture(to: "\(dir)/form-document-instalments-\(mode).png")
        }
        model.closeForms()
        // Add Documents with three files, one of them filed already.
        let folder = FileManager.default.temporaryDirectory.appending(path: "keystone-snap-bulk")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var files = [("2026-11-02 Rechnung Velo.pdf", "bike"), ("Lohnabrechnung November.pdf", "salary")].map { name, text in
            let url = folder.appending(path: name)
            try? Data("snapshot \(text)".utf8).write(to: url)
            return url
        }
        if let filed = model.fetch(Document.self).first(where: { $0.title == "Dentist check-up" }) {
            files.append(model.filer.url(filed.path))
        }
        model.receive(files: files)
        try await Task.sleep(for: .seconds(1))
        capture(to: "\(dir)/form-bulk-import-\(mode).png", window: NSApp.windows.first { $0.isSheet && $0.isVisible })
        model.bulkImport = nil
        try await Task.sleep(for: .seconds(0.5))
        // S-048: a bank statement to tick.
        let statement = folder.appending(path: "Kontoauszug November.csv")
        try? Data(SeedData.statementCSV.utf8).write(to: statement)
        model.readStatement(statement)
        try await Task.sleep(for: .seconds(1))
        capture(to: "\(dir)/form-import-statement-\(mode).png", window: NSApp.windows.first { $0.isSheet && $0.isVisible })
        model.statementReview = nil
        try await Task.sleep(for: .seconds(0.5))
        // S-008: the import sheet with Keystone already filled, offering the missing debts (only with APP_EARLIER_DB).
        if ProcessInfo.processInfo.environment["APP_EARLIER_DB"] != nil {
            // The seed has a Car loan too; renamed for the moment, the earlier one shows as missing.
            let car = model.fetch(Debt.self).first { $0.name == "Car loan" }
            car?.name = "Car loan (Bank)"
            model.showImport = true
            try await Task.sleep(for: .seconds(1.5))
            capture(to: "\(dir)/form-import-earlier-\(mode).png", window: NSApp.windows.first { $0.isSheet && $0.isVisible })
            model.showImport = false
            car?.name = "Car loan"
            try await Task.sleep(for: .seconds(0.5))
        }
        model.newPolicy()
        model.insuranceForm?.insurer = "Helsana"
        model.insuranceForm?.premiumText = "412.30"
        model.insuranceForm?.deductibleText = "2500"
        try await Task.sleep(for: .seconds(0.8))
        capture(to: "\(dir)/form-insurance-\(mode).png")
        model.closeForms()
        model.newContract()
        model.contractForm?.provider = "Swisscom"
        model.contractForm?.costText = "65"
        try await Task.sleep(for: .seconds(0.8))
        capture(to: "\(dir)/form-contract-\(mode).png")
        model.closeForms()
        model.newDate()
        try await Task.sleep(for: .seconds(0.8))
        capture(to: "\(dir)/form-important-date-\(mode).png")
        model.closeForms()
        model.newWarranty()
        try await Task.sleep(for: .seconds(0.8))
        capture(to: "\(dir)/form-warranty-\(mode).png")
        model.closeForms()
        model.newDebt()
        model.debtForm?.name = "Car loan"
        model.debtForm?.balanceText = "14800"
        model.debtForm?.rateText = "3.9"
        model.debtForm?.paymentText = "420"
        try await Task.sleep(for: .seconds(0.8))
        capture(to: "\(dir)/form-debt-\(mode).png")
        model.closeForms()
        model.newAsset()
        try await Task.sleep(for: .seconds(0.8))
        capture(to: "\(dir)/form-asset-\(mode).png")
        model.closeForms()
        // Live prices on, from made-up prices: snapshots never go online.
        model.priceFeedOverride = SnapshotPrices()
        model.settings.livePrices = true
        model.sidebar = .assets
        await model.updatePrices(force: true)
        try await Task.sleep(for: .seconds(0.8))
        capture(to: "\(dir)/assets-live-\(mode).png")
        model.settings.livePrices = false
        model.priceFeedOverride = nil
        // Overview with cards folded and moved (S-063).
        model.toggleFold("week", on: .overview)
        model.toggleFold("attention", on: .overview)
        model.moveSection("cash", by: -1, on: .overview, shown: LayoutPage.overview.sections)
        model.sidebar = .overview
        try await Task.sleep(for: .seconds(0.8))
        capture(to: "\(dir)/overview-folded-\(mode).png")
        model.settings.pageLayout = []
        model.save()
        model.sidebar = .debts
        if let fund = model.pensionAccounts.first(where: { $0.pillar == .pensionFund }) {
            model.edit(fund)
            try await Task.sleep(for: .seconds(0.8))
            capture(to: "\(dir)/form-pension-account-\(mode).png")
            if let statement = fund.latest { model.edit(statement) }
            try await Task.sleep(for: .seconds(0.8))
            capture(to: "\(dir)/form-pension-statement-\(mode).png")
            model.closeForms()
        }
        model.newEmergencyFund()
        try await Task.sleep(for: .seconds(0.8))
        capture(to: "\(dir)/form-goal-\(mode).png")
        model.closeForms()
        for tab in SidebarItem.retirement.tabs {
            model.show(tab)
            try await Task.sleep(for: .seconds(0.8))
            capture(to: "\(dir)/retirement-\(tab.rawValue)-\(mode).png")
        }
        // What if (S-059): Anna at 80% from next January and daycare from August, then the real entries again.
        let realScenario = model.scenarioChanges
        if let anna = model.scenarioEntries.first(where: { $0.summary == "Salary Anna" }) {
            let january = Day(Day.today.year + 1, 1, 1)
            model.scenarioChanges = [
                ScenarioChange(kind: .share, from: january, entryKey: anna.uuid.uuidString, percent: 80),
                ScenarioChange(kind: .addMonthly, from: Day(Day.today.year + 1, 8, 1), amount: 1800, description: "Daycare"),
            ]
        }
        for tab in SidebarItem.planning.tabs {
            model.show(tab)
            try await Task.sleep(for: .seconds(0.8))
            capture(to: "\(dir)/planning-\(tab.rawValue)-\(mode).png")
        }
        model.scenarioChanges = realScenario
        model.show(.goals)
        model.newMember()
        model.memberForm?.healthOpen = true
        try await Task.sleep(for: .seconds(0.8))
        capture(to: "\(dir)/form-member-\(mode).png")
        model.closeForms()
        model.householdMember = model.members.first { $0.name == "Anna Meier" }?.persistentModelID
        model.newMedicine()
        model.medicineForm?.supplyOpen = true
        try await Task.sleep(for: .seconds(0.8))
        capture(to: "\(dir)/form-medicine-\(mode).png")
        model.closeForms()
        // S-042: Agenda ▸ Tasks and the task form.
        model.show(.tasks)
        try await Task.sleep(for: .seconds(0.8))
        capture(to: "\(dir)/agenda-tasks-\(mode).png")
        // S-043: Agenda ▸ Appointments, then its form.
        model.show(.appointments)
        try await Task.sleep(for: .seconds(0.8))
        capture(to: "\(dir)/agenda-appointments-\(mode).png")
        model.newAppointment()
        try await Task.sleep(for: .seconds(0.8))
        capture(to: "\(dir)/form-appointment-\(mode).png")
        model.closeForms()
        model.show(.tasks)
        if let task = model.fetch(TaskItem.self).first(where: { $0.repeatRule == .weekly }) {
            model.edit(task)
            try await Task.sleep(for: .seconds(0.8))
            capture(to: "\(dir)/form-task-\(mode).png")
            model.closeForms()
        }
        // S-050: Notes with a note open.
        if let note = AppModel.orderedNotes(model.fetch(Note.self)).first {
            model.closeForms()
            model.sidebar = .notes
            try await Task.sleep(for: .seconds(0.8))
            model.noteSelection = note.persistentModelID
            try await Task.sleep(for: .seconds(0.8))
            capture(to: "\(dir)/notes-open-\(mode).png")
            model.noteSelection = nil
        }

        // S-041: a repeating entry's form with the picker of its regular dates.
        if let rent = model.fetch(Entry.self).first(where: { $0.recurrence == .monthly && $0.kind == .expense }) {
            model.sidebar = .transactions
            model.transactionsTab = .recurring
            model.selection = [rent.persistentModelID]
            model.changeOneTime(rent)
            try await Task.sleep(for: .seconds(0.8))
            capture(to: "\(dir)/form-entry-change-one-\(mode).png")
            model.closeForms()
        }
        model.newJob()
        try await Task.sleep(for: .seconds(0.8))
        capture(to: "\(dir)/form-employment-\(mode).png")
        model.closeForms()
        // S-037: Anna's entries only, with the bar under the toolbar.
        model.personView = model.members.first { $0.name == "Anna Meier" }?.persistentModelID
        model.sidebar = .transactions
        try await Task.sleep(for: .seconds(0.8))
        capture(to: "\(dir)/person-view-\(mode).png")
        model.personView = nil
        model.sidebar = .household
        model.householdMember = model.members.first { $0.name == "Anna Meier" }?.persistentModelID
        try await Task.sleep(for: .seconds(0.5))
        model.sidebar = .contracts
        for tab in SidebarItem.contracts.tabs {
            model.show(tab)
            try await Task.sleep(for: .seconds(0.8))
            capture(to: "\(dir)/contracts-\(tab.rawValue)-\(mode).png")
        }
        model.show(.contracts)
    }

    /// Captures the real window with screencapture, so glass, sidebars, and
    /// materials look exactly as on screen. That needs Screen Recording
    /// permission for the app that started this one (your terminal, or Claude).
    /// Without it, falls back to drawing the view hierarchy, which leaves
    /// sidebars and glass blank.
    /// The widget's sizes side by side, drawn on a desktop-like background with the system's widget corner.
    private static func renderWidgets(_ data: WidgetData, dark: Bool, to path: String) {
        let sizes: [(WidgetFamily, CGSize)] = [(.systemSmall, CGSize(width: 170, height: 170)), // grid: ok macOS widget sizes
                                               (.systemMedium, CGSize(width: 364, height: 170)), // grid: ok macOS widget sizes
                                               (.systemLarge, CGSize(width: 364, height: 382))] // grid: ok macOS widget sizes
        let sheet = HStack(alignment: .top, spacing: Space.xl) {
            ForEach(sizes.indices, id: \.self) { index in
                let (family, size) = sizes[index]
                KeystoneWidgetView(data: data, now: .now, family: family)
                    .padding(16)
                    .frame(width: size.width, height: size.height)
                    .background(.background.secondary, in: RoundedRectangle(cornerRadius: 22, style: .continuous)) // grid: ok the system's widget corner
            }
        }
        .padding(Space.xl)
        .background(dark ? Color.black : Color(white: 0.85))
        .environment(\.colorScheme, dark ? .dark : .light)
        .tint(Palette.accent)
        let renderer = ImageRenderer(content: sheet)
        renderer.scale = 2
        guard let image = renderer.cgImage else { return }
        let rep = NSBitmapImageRep(cgImage: image)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }

    /// One card in a window of its own, so it is seen whole.
    private static func captureCard(_ view: some View, _ name: String, _ mode: String, _ model: AppModel, to dir: String) async {
        let card = NSHostingView(rootView: view.padding(Space.margin).frame(width: Layout.reviewSheetWidth)
            .fixedSize(horizontal: false, vertical: true).background(.background).environment(model).modelContext(model.context))
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: card.fittingSize), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: mode == "light" ? .aqua : .darkAqua)
        window.contentView = card
        window.orderFront(nil)
        try? await Task.sleep(for: .seconds(0.8))
        capture(to: "\(dir)/\(name)-\(mode).png", window: window)
        window.close()
    }

    private static func capture(to path: String, window: NSWindow? = nil) {
        // Another app can hide this one while snapshots run (computer use hides
        // apps it does not control). Hidden windows cannot be captured.
        if NSApp.isHidden { NSApp.unhideWithoutActivation() }
        guard let window = window ?? NSApp.windows.first(where: { $0.canBecomeMain && !$0.isSheet }) else {
            print("SNAPSHOT no window")
            return
        }
        // Active, like a window someone is using: real accent colors and focus rings.
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        let size = window.contentView?.bounds.size ?? .zero
        GridProbes.shared.write(to: path.replacingOccurrences(of: ".png", with: "-layout.json"), window: size)
        try? FileManager.default.removeItem(atPath: path)
        // The first capture of a run sometimes misses the window. Try three times.
        for _ in 1...3 {
            let shot = Process()
            shot.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            shot.arguments = ["-x", "-o", "-l", String(window.windowNumber), path]
            try? shot.run()
            shot.waitUntilExit()
            if FileManager.default.fileExists(atPath: path) {
                print("SNAPSHOT \(path)")
                return
            }
            Thread.sleep(forTimeInterval: 0.5)
        }
        guard let view = window.contentView?.superview ?? window.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        if let data = rep.representation(using: .png, properties: [:]) {
            try? data.write(to: URL(fileURLWithPath: path))
            print("SNAPSHOT \(path) (fallback: no Screen Recording permission, sidebars and glass are blank)")
        }
    }
}

/// Made-up prices for the live-prices snapshot; "MADE" has none, to show the note about a symbol.
private struct SnapshotPrices: PriceFeed {
    func share(_ symbol: String) async throws -> Quote? {
        symbol == "VT" ? Quote(price: Decimal(string: "131.40")!, currency: "USD", at: .now) : nil
    }

    func crypto(_ ids: [String]) async throws -> [String: Quote] {
        ["bitcoin": Quote(price: 71_250, currency: "CHF", at: .now)]
    }

    func toCHF(_ currency: String) async throws -> Decimal? { currency == "USD" ? Decimal(string: "0.80") : 1 }
}
