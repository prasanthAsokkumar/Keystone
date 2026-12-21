import Foundation
import SwiftData
import KeystoneKit

/// Sample data for snapshots: APP_SEED=1 with APP_STORE in /tmp fills an empty store with the made-up
/// Meier household in Basel. Only what a person can create in the app: members, accounts, entries.
@MainActor
enum SeedData {
    /// A made-up November statement of the Meiers' household account, PostFinance-style CSV (S-048).
    static let statementCSV = """
        Konto:;CH12 0900 0000 1234 5678 9
        Buchungsdatum;Avisierungstext;Betrag;Saldo
        30.11.2026;MIGROS BASEL M-PARC;-87.40;6'030.75
        28.11.2026;SBB CFF FFS MOBILE;-24.80;6'118.15
        25.11.2026;LOHN NOVATEC AG;7'850.00;6'142.95
        21.11.2026;IWB INDUSTRIELLE WERKE BASEL;-142.60;-1'707.05
        18.11.2026;APOTHEKE ZUM ROTEN HAUS;-38.20;-1'564.45
        12.11.2026;COOP PRONTO BASEL;-19.95;-1'526.25
        05.11.2026;SPENDE UNICEF SCHWEIZ;-50.00;-1'506.30
        """

    static func insertIfRequested(into model: AppModel) {
        guard ProcessInfo.processInfo.environment["APP_SEED"] == "1" else { return }
        guard Store.isOverridden else {
            print("APP_SEED ignored: APP_STORE must be a file in /tmp")
            return
        }
        guard model.isEmpty else { return }
        insert(into: model, today: .today)
    }

    static func insert(into model: AppModel, today: Day) {
        let context = model.context
        let lukas = Member(name: "Lukas Meier", birthDate: Day(1986, 4, 12)), anna = Member(name: "Anna Meier", birthDate: Day(1988, 9, 3))
        let sofia = Member(name: "Sofia Meier", birthDate: Day(2019, 2, 20))
        [lukas, anna, sofia].forEach(context.insert)
        anna.phone = "079 555 43 21"
        anna.email = "anna.meier@example.ch"
        anna.bloodType = "A+"
        anna.allergies = "Penicillin"
        anna.familyDoctor = "Dr. med. R. Weber, 061 555 01 23"
        anna.emergencyContact = "Lukas Meier, 079 555 12 34"
        lukas.phone = "079 555 12 34"
        lukas.emergencyContact = "Anna Meier, 079 555 43 21"

        let household = Account(name: "Household Account", kind: .current, iban: "CH93 0076 2011 6238 5295 7", order: 0)
        let savings = Account(name: "Savings", kind: .savings, order: 1)
        let card = Account(name: "Credit Card", kind: .creditCard, overdraftLimit: 5000, order: 2)
        [household, savings, card].forEach(context.insert)

        let start = today.adding(months: -14).monthStart
        func add(_ summary: String, _ category: String, _ amount: Decimal, _ kind: EntryKind, _ recurrence: Recurrence,
                 day: Int, monthsAgo: Int? = nil, account: Account? = nil, to: Account? = nil, member: Member? = nil) {
            let date = monthsAgo.map { Day(today.adding(months: -$0).year, today.adding(months: -$0).month, day) }
                ?? Day(start.year, start.month, day)
            context.insert(Entry(summary: summary, category: category, amount: amount, kind: kind, recurrence: recurrence,
                                 date: date, account: account, toAccount: to, member: member))
        }
        add("Salary Lukas", "Salary", 7200, .income, .monthly, day: 25, member: lukas)
        add("Salary Anna", "Salary", 4100, .income, .monthly, day: 25, member: anna)
        add("Rent", "Rent", 2450, .expense, .monthly, day: 1)
        add("Health insurance", "Health insurance", 1260, .expense, .monthly, day: 1)
        add("Groceries", "Groceries", 1100, .expense, .monthly, day: 5)
        add("Swisscom Mobile", "Subscriptions", 65, .expense, .monthly, day: 12, account: card)
        add("Half-fare travelcards", "Transport", 570, .expense, .yearly, day: 20, member: lukas)
        add("Contents and liability insurance", "Other insurance", 410, .expense, .yearly, day: 15)
        add("Childcare", "Childcare", 1450, .expense, .monthly, day: 28, member: sofia)
        add("Pillar 3a", "Pillar 3a", 600, .expense, .monthly, day: 27, member: lukas)
        add("Tax instalments", "Taxes", 1350, .expense, .monthly, day: 20)
        add("To savings", "", 800, .transfer, .monthly, day: 26, account: household, to: savings)
        add("Dentist", "Medical costs", 340, .expense, .oneTime, day: 9, monthsAgo: 1, member: anna)
        add("Bike for Sofia", "Other", 890, .expense, .oneTime, day: 14, monthsAgo: 0, account: card, member: sofia)
        add("Washing machine repair", "Other", 500, .expense, .oneTime, day: 3, monthsAgo: 4)
        add("Tax refund", "Other", 1180, .income, .oneTime, day: 18, monthsAgo: 5)
        model.save()
        // Policies add their premiums as entries, so they come before the balances are matched.
        insertPolicies(into: model, today: today, members: [lukas, anna, sofia])
        // Debt payments count in the balances too.
        insertDebts(into: model, today: today, members: [lukas, anna, sofia])

        let ledger = model.ledger(today: today)
        for (account, balance) in [(household, Decimal(12_400)), (savings, 32_080), (card, -890)] {
            account.openingBalance = ledger.openingBalance(matching: balance, for: account)
        }
        model.save()
        insertDocuments(into: model, today: today, members: [lukas, anna, sofia])
        insertContracts(into: model, today: today, members: [lukas, anna, sofia])
        insertDates(into: model, today: today, members: [lukas, anna, sofia])
        insertWarranties(into: model, today: today, members: [lukas, anna, sofia])
        insertAssets(into: model, today: today, members: [lukas, anna, sofia])
        insertPensions(into: model, today: today, members: [lukas, anna, sofia])
        insertGoals(into: model, today: today, savings: savings)
        insertMedicines(into: model, today: today, members: [lukas, anna, sofia])
        insertWork(into: model, today: today, members: [lukas, anna])
        insertTasks(into: model, today: today, members: [lukas, anna, sofia])
        insertShopping(into: model, today: today, members: [lukas, anna, sofia])
        insertAppointments(into: model, today: today, members: [lukas, anna, sofia])
        insertNotes(into: model)
        insertMoneyToFind(into: model, today: today, members: [lukas, anna])
        insertCases(into: model, today: today, members: [lukas, anna])
        insertScans(into: model, today: today)
        // Entries start 14 months back, too short for last year's rate: the Meiers entered one by hand.
        model.settings.taxRate = 14
        model.settings.taxCommune = 2701
        // Seed stores live in /tmp and get the in-memory notifications, so reminders can be on for the snapshots.
        model.settings.remindersOn = true
        model.save()
    }

    /// A parents' evening in two days, Lukas's check-up next week, Sofia's school trip, and a past dentist visit.
    static func insertNotes(into model: AppModel) {
        let holiday = Note(title: "Holiday ideas", body: "Ticino in July, or the coast in Portugal.\nAsk Sofia’s school about the dates.",
                           project: "Holidays")
        holiday.isPinned = true
        let kitchen = Note(title: "Kitchen renovation", body: "Ask the landlord about the new oven.", project: "Home")
        kitchen.updatedAt = .now.addingTimeInterval(-3 * 86_400)
        let gifts = Note(title: "Gift ideas", body: "Anna: a pottery course. Lukas: new hiking boots.")
        gifts.updatedAt = .now.addingTimeInterval(-9 * 86_400)
        [holiday, kitchen, gifts].forEach(model.context.insert)
    }

    static func insertAppointments(into model: AppModel, today: Day, members: [Member]) {
        let (lukas, anna, sofia) = (members[0], members[1], members[2])
        func at(_ day: Day, _ hour: Int, _ minute: Int = 0) -> Date {
            Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: day.date()) ?? day.date()
        }
        let evening = Appointment(title: "Parents' evening", start: at(today.adding(days: 2), 19), end: at(today.adding(days: 2), 20))
        evening.member = anna
        evening.place = "Primarschule Gotthelf"
        evening.remindMinutesBefore = 60
        let checkUp = Appointment(title: "Check-up", start: at(today.adding(days: 6), 9), end: at(today.adding(days: 6), 9, 30))
        checkUp.member = lukas
        checkUp.place = "Dr. med. R. Weber"
        checkUp.notes = "Bring the insurance card"
        checkUp.remindMinutesBefore = 1440
        let trip = Appointment(title: "School ski trip", start: at(today.adding(days: 40), 0), end: at(today.adding(days: 44), 0), isAllDay: true)
        trip.member = sofia
        trip.place = "Adelboden"
        let dentist = Appointment(title: "Dentist", start: at(today.adding(days: -26), 14), end: at(today.adding(days: -26), 14, 45))
        dentist.member = anna
        [evening, checkUp, trip, dentist].forEach(model.context.insert)
        model.save()
    }

    /// Something for Money Found: a subscription that got dearer, a forgotten one, a double charge and a donation.
    static func insertMoneyToFind(into model: AppModel, today: Day, members: [Member]) {
        func add(_ summary: String, _ category: String, _ amount: String, on date: Day, _ recurrence: Recurrence = .oneTime,
                 until end: Day? = nil, reference: String? = nil) {
            let entry = Entry(summary: summary, category: category, amount: Decimal(string: amount)!, kind: .expense,
                              recurrence: recurrence, date: date, endDate: end)
            entry.bankReference = reference
            model.context.insert(entry)
        }
        let first = today.monthStart.adding(months: -11)
        add("Streamflix", "Subscriptions", "18.90", on: first, .monthly, until: today.monthStart.adding(months: -4))
        add("Streamflix", "Subscriptions", "21.90", on: today.monthStart.adding(months: -3), .monthly)
        for month in 1...4 {
            add("FITAPP PRO 88\(month)1", "Other", "14.90", on: today.monthStart.adding(months: -month).adding(days: 10), reference: "made-up-fit-\(month)")
        }
        add("Velo Basel", "Other", "149.00", on: today.adding(days: -20), reference: "made-up-velo-1")
        add("Velo Basel", "Other", "149.00", on: today.adding(days: -19), reference: "made-up-velo-2")
        add("Spende Alpenverein Basel", "Other", "150.00", on: today.adding(days: -33))
        model.save()
    }

    /// Anna's gym was cancelled three weeks ago without an answer; Lukas's question about the power bill isn't sent yet.
    static func insertCases(into model: AppModel, today: Day, members: [Member]) {
        let (lukas, anna) = (members[0], members[1])
        model.settings.letterAddress = "Rheingasse 12\n4058 Basel"
        model.settings.letterName = "Anna Meier"
        func add(_ kind: CaseKind, _ recipient: String, _ address: String, subject: String, by member: Member) -> HandledCase {
            let handled = HandledCase(kind: kind)
            handled.recipient = recipient
            handled.recipientAddress = address
            handled.subject = subject
            handled.member = member
            handled.senderName = member.name
            handled.senderAddress = model.settings.letterAddress
            model.context.insert(handled)
            return handled
        }
        let gym = add(.cancelContract, "Fitnesspark Basel", "Musterstrasse 1\n4051 Basel", subject: "Fitnessabonnement", by: anna)
        gym.contract = model.contracts.first { $0.provider == "Fitnesspark Basel" }
        gym.date = gym.contract?.termEnd
        gym.arriveBy = gym.contract?.nextDeadline(today: today)?.cancelBy
        gym.sentOn = today.adding(days: -22)
        gym.followUpOn = today.adding(days: -1)
        gym.createdAt = today.adding(days: -22).date()
        let power = add(.disputeBill, "IWB Basel", "Musterweg 5\n4008 Basel", subject: "Electricity Q4", by: lukas)
        power.bill = model.fetch(Document.self).first { $0.title == "Electricity Q4" }
        power.date = power.bill?.date
        power.amount = power.bill?.amount
        power.details = "Der Zählerstand stimmt nicht mit meiner Ablesung überein."
        let laptop = add(.warrantyClaim, "Digitec", "Musterplatz 3\n8005 Zürich", subject: "Laptop", by: lukas)
        laptop.sentOn = today.adding(days: -60)
        laptop.outcome = .accepted
        laptop.closedOn = today.adding(days: -45)
        model.save()
    }

    /// The plants are a day overdue; Lukas sends the tax return, Sofia's passport needs renewing.
    static func insertTasks(into model: AppModel, today: Day, members: [Member]) {
        let (lukas, sofia) = (members[0], members[2])
        let plants = TaskItem(title: "Water the balcony plants", due: today.adding(days: -1))
        plants.repeatRule = .weekly
        let taxReturn = TaskItem(title: "Send tax return", due: today.adding(days: 9))
        taxReturn.member = lukas
        taxReturn.notes = "Certificates are under Taxes"
        let passport = TaskItem(title: "Renew Sofia's passport", due: today.adding(days: 24))
        passport.member = sofia
        let done = TaskItem(title: "Book the winter tyre change", due: today.adding(days: -10))
        done.completedOn = today.adding(days: -12)
        [plants, taxReturn, passport, done].forEach(model.context.insert)
        model.save()
    }

    /// Everybody adds to it: the week's food, and a sofa and a stroller to look for.
    static func insertShopping(into model: AppModel, today: Day, members: [Member]) {
        let (lukas, anna, sofia) = (members[0].name, members[1].name, members[2].name)
        let list: [(String, ShoppingGroup, String, Decimal?, String, Int?)] = [
            ("2 l milk", .groceries, anna, nil, "", nil), ("Bread", .groceries, lukas, nil, "", nil), ("Apples", .groceries, sofia, nil, "The red ones", nil),
            ("Dishwasher tablets", .supplies, anna, nil, "", nil), ("Baby stroller", .children, anna, 650, "Second-hand is fine", nil),
            ("New sofa", .home, lukas, 1_890, "Grey, at most 220 cm wide", nil), ("Winter boots", .clothes, sofia, 120, "Size 36", nil),
            ("Coffee", .groceries, lukas, nil, "", 1), ("Batteries", .supplies, anna, nil, "AA", 3),
        ]
        for (index, (name, group, who, price, notes, daysAgo)) in list.enumerated() {
            let item = ShoppingItem(name: name, group: group)
            model.context.insert(item)
            (item.addedBy, item.price, item.notes) = (who, price, notes)
            item.boughtOn = daysAgo.map { today.adding(days: -$0) }
            item.createdAt = Date.now.addingTimeInterval(Double(index - list.count) * 60)
        }
        model.save()
    }

    /// Anna is a nurse in Basel; Lukas works for an insurer with sick pay insurance.
    static func insertWork(into model: AppModel, today: Day, members: [Member]) {
        let (lukas, anna) = (members[0], members[1])
        let spital = Employment(employer: "Spital Basel Nord")
        spital.member = anna
        spital.role = "Nurse"
        spital.workload = 80
        spital.startedOn = today.adding(years: -3).adding(months: -2)
        spital.managerName = "Martin Frei"
        spital.managerPhone = "061 555 20 10"
        spital.managerEmail = "m.frei@example.ch"
        spital.hrPhone = "061 555 20 00"
        spital.reportBeforeMinutes = 6 * 60 + 30
        spital.certificateFromDay = 3
        spital.accidentInsurer = "Suva"
        let office = Employment(employer: "Rheinblick Versicherungen")
        office.member = lukas
        office.role = "Analyst"
        office.startedOn = today.adding(years: -6)
        office.managerName = "Claudia Roth"
        office.managerEmail = "c.roth@example.ch"
        office.reportBy = .email
        office.reportBeforeMinutes = 9 * 60
        office.certificateFromDay = 4
        office.sickPayInsurer = "Rhein Taggeld AG"
        [spital, office].forEach(model.context.insert)
        model.save()
    }

    /// Anna's hay fever tablets run out next week; Lukas takes a thyroid tablet every morning.
    static func insertMedicines(into model: AppModel, today: Day, members: [Member]) {
        let (lukas, anna) = (members[0], members[1])
        let antihistamine = Medicine(name: "Antihistamine")
        antihistamine.strength = "10 mg"
        antihistamine.member = anna
        antihistamine.unit = "tablet"
        antihistamine.morning = true
        antihistamine.reason = "Hay fever"
        antihistamine.stock = 12
        antihistamine.countedOn = today.adding(days: -3)
        antihistamine.packSize = 30
        let thyroid = Medicine(name: "Levothyroxine")
        thyroid.strength = "50 µg"
        thyroid.member = lukas
        thyroid.unit = "tablet"
        thyroid.morning = true
        thyroid.reason = "Thyroid"
        thyroid.stock = 70
        thyroid.countedOn = today.adding(days: -20)
        thyroid.packSize = 100
        thyroid.prescriptionUntil = today.adding(months: 2)
        let ibuprofen = Medicine(name: "Ibuprofen")
        ibuprofen.strength = "400 mg"
        ibuprofen.member = anna
        ibuprofen.unit = "tablet"
        ibuprofen.asNeeded = true
        ibuprofen.reason = "Headache"
        [antihistamine, thyroid, ibuprofen].forEach(model.context.insert)
        model.save()
    }

    /// A deposit for a flat kept in the savings account, a holiday saved by hand, and a reached goal.
    static func insertGoals(into model: AppModel, today: Day, savings: Account) {
        func add(_ name: String, _ target: Decimal, by date: Day?, in account: Account? = nil, saved: Decimal = 0) {
            let goal = SavingsGoal(name: name, target: target)
            goal.targetDate = date
            goal.account = account
            goal.saved = saved
            goal.order = model.fetch(SavingsGoal.self).count
            model.context.insert(goal)
        }
        add("Deposit for a flat", 60_000, by: Day(today.year + 2, 12, 31), in: savings)
        add("Summer holiday in Japan", 7_500, by: Day(today.year + 1, 7, 1), saved: 2_400)
        add("New sofa", 1_800, by: nil, saved: 1_800)
        model.save()
    }

    /// A bike, a laptop and a coffee machine whose warranty has ended.
    static func insertWarranties(into model: AppModel, today: Day, members: [Member]) {
        func add(_ item: String, at store: String, _ purchased: Day, _ price: Decimal, member: Member? = nil, months: Int = 24) {
            let warranty = Warranty(item: item, purchased: purchased)
            warranty.store = store
            warranty.price = price
            warranty.member = member
            warranty.months = months
            model.context.insert(warranty)
        }
        add("Bike for Sofia", at: "Velo Basel", Day(today.year, today.month, 14).adding(months: today.day >= 14 ? 0 : -1), 890, member: members[2])
        add("Laptop", at: "Digitec", today.adding(months: -22), 1_290, member: members[0])
        add("Washing machine", at: "Fust", today.adding(months: -40), 1_650, months: 36)
        add("Coffee machine", at: "Interdiscount", today.adding(months: -30), 349)
        model.save()
    }

    /// Passports, an MFK, tyres and the vignette.
    static func insertDates(into model: AppModel, today: Day, members: [Member]) {
        func add(_ kind: ImportantDateKind, _ member: Member?, _ date: Day, title: String = "") {
            let item = ImportantDate(title: title.isEmpty ? String(localized: kind.title) : title, kind: kind, date: date)
            item.member = member
            item.leadDays = kind.defaultLeadDays
            item.repeatMonths = kind.defaultRepeatMonths
            model.context.insert(item)
        }
        add(.passport, members[2], today.adding(days: 70))
        add(.idCard, members[1], today.adding(years: 3))
        add(.mfk, members[0], Day(today.year + 1, 9, 30), title: "MFK Skoda")
        add(.tyres, nil, Day(today.year, 10, 15), title: "Winter tyres off")
        add(.vignette, nil, Day(today.year + 1, 1, 31))
        model.save()
    }

    /// A car loan paid monthly and a family loan paid back all at once.
    static func insertDebts(into model: AppModel, today: Day, members: [Member]) {
        let car = Debt(name: "Car loan", balance: 14_800, start: today.monthStart.adding(months: -10))
        car.yearlyRate = Decimal(string: "3.9")!
        car.monthlyPayment = 420
        car.firstPayment = car.start.adding(months: 1)
        car.member = members[0]
        let family = Debt(name: "Loan from parents", balance: 5_000, start: today.monthStart.adding(months: -3))
        family.repayment = .allAtOnce
        family.firstPayment = today.monthStart.adding(months: 8)
        family.order = 1
        model.context.insert(car)
        model.context.insert(family)
        let extra = DebtPayment(date: today.monthStart.adding(months: -4).adding(days: 9), amount: 1_000)
        model.context.insert(extra)
        extra.debt = car
        model.save()
    }

    /// An ETF, Lukas's employer shares with some still to vest, a little crypto, the car and money lent.
    static func insertAssets(into model: AppModel, today: Day, members: [Member]) {
        func add(_ name: String, _ kind: AssetKind, _ member: Member?, at institution: String = "", symbol: String = "",
                 values: [(Int, Decimal)], units: [(Int, Decimal)] = []) {
            let asset = Asset(name: name, kind: kind)
            asset.member = member
            asset.institution = institution
            asset.symbol = symbol
            asset.order = model.fetch(Asset.self).count
            model.context.insert(asset)
            for (monthsAgo, value) in values { model.record(value, on: today.adding(months: -monthsAgo), for: asset) }
            for (months, count) in units {
                let unit = AssetUnit(date: today.adding(months: months), units: count)
                model.context.insert(unit)
                unit.asset = asset
            }
        }
        add("World ETF", .fund, members[0], at: "PostFinance", symbol: "VT", values: [(13, 18_400), (6, 20_150), (0, 21_870)],
            units: [(-30, 120), (-12, 40)])
        add("Employer shares", .shares, members[0], at: "Equatex", symbol: "MADE", values: [(1, 9_600)],
            units: [(-18, 60), (-6, 20), (6, 20)])
        add("Bitcoin", .crypto, members[1], at: "Relai", symbol: "BTC", values: [(2, 3_250)])
        add("Skoda Octavia", .vehicle, nil, values: [(15, 21_000)])
        add("Loan to a friend", .moneyLent, members[1], values: [(4, 1_500)])
        model.save()
    }

    /// AHV, pension funds and 3a accounts for Lukas and Anna, with two years of letters.
    static func insertPensions(into model: AppModel, today: Day, members: [Member]) {
        func add(_ name: String, _ pillar: PensionPillar, _ member: Member, letters: [(yearsAgo: Int, balance: Decimal, pension: Decimal?, capital: Decimal?, buyIn: Decimal?)]) {
            let account = PensionAccount(name: name, pillar: pillar)
            account.member = member
            account.order = model.fetch(PensionAccount.self).count
            model.context.insert(account)
            for letter in letters {
                let statement = PensionStatement(date: Day(today.year - letter.yearsAgo, 1, 1), balance: letter.balance)
                statement.projectedPension = letter.pension
                statement.projectedCapital = letter.capital
                statement.buyInPotential = letter.buyIn
                model.context.insert(statement)
                statement.account = account
            }
        }
        add("AHV", .ahv, members[0], letters: [(0, 0, 28_900, nil, nil)])
        add("Pensionskasse Basel", .pensionFund, members[0], letters: [(1, 118_400, 31_200, 512_000, 64_000), (0, 131_900, 31_800, 518_000, 61_500)])
        add("VIAC 3a", .pillar3a, members[0], letters: [(1, 27_300, nil, nil, nil), (0, 35_850, nil, nil, nil)])
        add("AHV", .ahv, members[1], letters: [(0, 0, 24_100, nil, nil)])
        add("Pensionskasse Rhein", .pensionFund, members[1], letters: [(0, 74_200, 19_400, 301_000, 38_000)])
        add("Frankly 3a", .pillar3a, members[1], letters: [(0, 18_600, nil, nil, nil)])
        model.save()
    }

    /// Mobile, rent and gym; the first two are paid by entries that already exist.
    static func insertContracts(into model: AppModel, today: Day, members: [Member]) {
        let entries = model.fetch(Entry.self)
        func add(_ provider: String, _ kind: ContractKind, _ member: Member?, cost: Decimal, end: Day?, notice: Int,
                 entry summary: String? = nil, number: String = "") {
            let contract = Contract(provider: provider, kind: kind)
            contract.member = member
            contract.cost = cost
            contract.termEnd = end
            contract.noticeMonths = notice
            contract.customerNumber = number
            contract.costEntry = summary.flatMap { name in entries.first { $0.summary == name } }
            contract.order = model.fetch(Contract.self).count
            model.context.insert(contract)
        }
        add("Swisscom", .mobile, members[0], cost: 65, end: Day(today.year + 1, 2, 28), notice: 2, entry: "Swisscom Mobile", number: "MADE-UP-77")
        add("Hausverwaltung Rhein AG", .rent, nil, cost: 2_450, end: nil, notice: 3, entry: "Rent")
        add("Fitnesspark Basel", .gym, members[1], cost: 89, end: Day(today.year + 1, 6, 30), notice: 2)
        model.save()
    }

    /// The Meiers' policies: health insurance per person, contents and liability, car.
    static func insertPolicies(into model: AppModel, today: Day, members: [Member]) {
        let yearEnd = Day(today.year, 12, 31)
        func add(_ insurer: String, _ kind: InsuranceKind, _ member: Member?, premium: Decimal, _ recurrence: Recurrence,
                 deductible: Decimal? = nil, end: Day?, number: String = "") {
            let policy = InsurancePolicy(insurer: insurer, kind: kind)
            policy.member = member
            policy.premium = premium
            policy.premiumRecurrence = recurrence
            policy.deductible = deductible
            policy.termEnd = end
            policy.noticeMonths = kind.defaultNoticeMonths
            policy.policyNumber = number
            policy.order = model.fetch(InsurancePolicy.self).count
            model.context.insert(policy)
            if kind.isHealth { model.syncPremium(of: policy, add: true, from: Day(today.year, 1, 1)) }
        }
        add("Helsana", .healthBasic, members[0], premium: 412.30, .monthly, deductible: 2_500, end: yearEnd, number: "MADE-UP-001")
        add("Helsana", .healthBasic, members[1], premium: 398.90, .monthly, deductible: 1_500, end: yearEnd)
        add("Helsana", .healthBasic, members[2], premium: 112.40, .monthly, deductible: 0, end: yearEnd)
        add("Helsana", .healthSupplementary, members[1], premium: 38.50, .monthly, end: yearEnd)
        add("Mobiliar", .householdLiability, nil, premium: 410, .yearly, end: Day(today.year + 1, 3, 31))
        add("AXA", .car, members[0], premium: 1_180, .yearly, end: Day(today.year + 1, 5, 31))
        model.save()
    }

    /// Papers of the made-up Meier household, each with a small file in the test documents folder.
    static func insertDocuments(into model: AppModel, today: Day, members: [Member]) {
        let (lukas, anna, sofia) = (members[0], members[1], members[2])
        let scratch = FileManager.default.temporaryDirectory.appending(path: "keystone-seed-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        func add(_ title: String, _ kind: DocumentKind, from sender: String, member: Member?, daysAgo: Int,
                 amount: Decimal? = nil, dueIn: Int? = nil, paidDaysAgo: Int? = nil) {
            let document = Document(title: title, kind: kind, date: today.adding(days: -daysAgo))
            document.sender = sender
            document.member = member
            document.amount = amount
            document.dueDate = dueIn.map { today.adding(days: $0) }
            document.paidOn = paidDaysAgo.map { today.adding(days: -$0) }
            let file = scratch.appending(path: "\(title).pdf")
            try? Data("Made-up \(kind.englishName) \(title) \(sender)".utf8).write(to: file)
            document.fileHash = DocumentFiler.hash(of: file) ?? ""
            document.path = (try? model.filer.add(file, kind: kind, title: title, date: document.date, person: member?.name)) ?? ""
            model.context.insert(document)
        }
        add("Dentist check-up", .bill, from: "Zahnarztpraxis Basel", member: anna, daysAgo: 12, amount: 340, dueIn: 18)
        add("Electricity Q4", .bill, from: "IWB Basel", member: nil, daysAgo: 20, amount: 286.40, dueIn: -3)
        add("Swisscom November", .invoice, from: "Swisscom", member: nil, daysAgo: 35, amount: 65, dueIn: -5, paidDaysAgo: 6)
        add("Salary November", .payslip, from: "Roche", member: lukas, daysAgo: 8)
        add("Kindergarten place", .letter, from: "Erziehungsdepartement Basel-Stadt", member: sofia, daysAgo: 40)
        add("Household contents policy", .policy, from: "Mobiliar", member: nil, daysAgo: 300)
        add("VIAC 3a certificate \(today.year)", .statement, from: "VIAC", member: lukas, daysAgo: 2)
        add("Tax assessment 2025", .notice, from: "Steuerverwaltung Basel-Stadt", member: nil, daysAgo: 60)
        add("Leistungsabrechnung Physiotherapie", .bill, from: "Helsana", member: anna, daysAgo: 25, amount: 186.50, dueIn: 5)
        add("Leistungsabrechnung Kinderarzt", .bill, from: "Helsana", member: sofia, daysAgo: 90, amount: 42.80, dueIn: -60, paidDaysAgo: 62)
        add("Physiotherapie Rücken", .bill, from: "Physiopraxis Rhein", member: lukas, daysAgo: 48, amount: 288, dueIn: -18, paidDaysAgo: 20)
        add("Eye examination", .bill, from: "Augenklinik Basel", member: sofia, daysAgo: 75, amount: 164.35, dueIn: -45, paidDaysAgo: 47)
        model.fetch(Document.self).first { $0.title == "Eye examination" }?.claimSentOn = today.adding(days: -52)
        add("Tax bill 2025", .bill, from: "Steuerverwaltung Basel-Stadt", member: nil, daysAgo: 70, amount: 4_800, dueIn: -40)
        if let taxBill = model.fetch(Document.self).first(where: { $0.title == "Tax bill 2025" }) {
            taxBill.instalments = InstalmentPlan.split(total: 4_800, count: 6, first: today.adding(days: -40)).enumerated().map { index, plan in
                let part = Instalment(dueDate: plan.dueDate, amount: plan.amount)
                if index < 2 { part.paidOn = plan.dueDate }
                model.context.insert(part)
                return part
            }
        }
        model.save()
    }
}
