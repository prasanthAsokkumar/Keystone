import Foundation
import SwiftData
import KeystoneKit

/// M4's checks, one block per story, after M3's.
extension SelfTest {
    static func runM4(_ model: AppModel) async {
        // S-050 Notes
        let note = model.newNote()
        check("S-050 New Note opens an empty note on Notes", model.sidebar == .notes
              && model.noteSelection == note.persistentModelID && note.title.isEmpty)
        note.title = "Selftest plans"
        note.body = "Half a sentence"
        model.noteChanged(note)
        func onDisk() -> String? {
            let fresh = ModelContext(model.container)
            return (try? fresh.fetch(FetchDescriptor<Note>()))?.first { $0.title == "Selftest plans" }?.body
        }
        let waiting = onDisk()
        model.saveNotesNow()
        check("S-050 quitting mid-sentence saves what was typed", waiting != "Half a sentence" && onDisk() == "Half a sentence")
        note.body = "Half a sentence, and the rest"
        model.noteChanged(note)
        // The save waits half a second after the last key; on a busy Mac it can take a little longer to run.
        for _ in 0..<30 where onDisk() != "Half a sentence, and the rest" { try? await Task.sleep(for: .seconds(0.1)) }
        check("S-050 typing saves by itself a moment later", onDisk() == "Half a sentence, and the rest")
        note.project = "Selftest garden"
        model.noteChanged(note)
        model.saveNotesNow()
        check("S-050 a note's project joins the project list", model.noteProjects.contains("Selftest garden"))
        let older = Note(title: "Selftest older", body: "")
        older.updatedAt = .now.addingTimeInterval(-86_400)
        model.context.insert(older)
        model.togglePin(older)
        let order = AppModel.orderedNotes(model.fetch(Note.self)).map(\.title)
        check("S-050 a pinned note comes first", order.firstIndex(of: "Selftest older").map { i in
            order.prefix(i).allSatisfy { title in model.fetch(Note.self).first { $0.title == title }?.isPinned == true } } == true)
        model.undoManager?.removeAllActions()
        model.delete(note)
        check("S-050 Delete removes the note", !model.fetch(Note.self).contains { $0.title == "Selftest plans" })
        model.undoManager?.undo()
        check("S-050 Undo brings it back", model.fetch(Note.self).contains { $0.title == "Selftest plans" && $0.project == "Selftest garden" })
        model.undoManager?.removeAllActions()
        for n in model.fetch(Note.self) where n.title.hasPrefix("Selftest") { model.context.delete(n) }
        model.save()
        model.noteSelection = nil
        model.notice = nil
        await runSearch(model)
        runNew(model)
        runStatement(model)
        runSorting(model)
    }

    /// S-049 Sort any list: the choice is saved with the data; manual lists reorder by dragging one onto another.
    static func runSorting(_ model: AppModel) {
        let names = ["Selftest Gym", "Selftest Alpha Mobile", "Selftest Mid Internet"]
        let made = names.enumerated().map { index, name in
            let contract = Contract(provider: name, kind: .other)
            contract.order = index
            contract.cost = Decimal(10 * (index + 1))
            model.context.insert(contract)
            return contract
        }
        model.save()
        let options = SortOptions.contracts(today: .today)
        func shown() -> [String] { model.sorted(made, list: .contracts, options: options).map(\.provider) }
        model.setListSort(nil, for: .contracts)
        check("S-049 a list starts in its manual order", shown() == names)
        model.setListSort(ListSort(column: "name", ascending: true), for: .contracts)
        check("S-049 choosing a column sorts by it", shown() == ["Selftest Alpha Mobile", "Selftest Gym", "Selftest Mid Internet"])
        model.setListSort(ListSort(column: "amount", ascending: false), for: .contracts)
        let fresh = ModelContext(model.container)
        let saved = (try? fresh.fetch(FetchDescriptor<HouseholdSettings>()))?.first?.listSorts ?? []
        check("S-049 the sort is saved with the data, so it survives a restart",
              ListSort.read(saved)["contracts"] == ListSort(column: "amount", ascending: false)
              && shown() == ["Selftest Mid Internet", "Selftest Alpha Mobile", "Selftest Gym"])
        let documents = model.tableSort(.documents, DocumentRow.table)
        documents.wrappedValue = [KeyPathComparator(\DocumentRow.title, order: .forward)]
        check("S-049 a table remembers the column title clicked", model.listSort(.documents) == ListSort(column: "title", ascending: true)
              && documents.wrappedValue.first?.keyPath == \DocumentRow.title)
        model.setListSort(nil, for: .documents)
        model.setListSort(nil, for: .contracts)
        model.move(made[2].dragKey, onto: made[0], in: made)
        let reordered = (try? ModelContext(model.container).fetch(FetchDescriptor<Contract>()))?
            .filter { contract in made.contains { $0.uuid == contract.uuid } }.sorted { $0.order < $1.order }.map(\.provider)
        check("S-049 in manual order, dropping a row on another moves it there and is saved",
              shown() == ["Selftest Mid Internet", "Selftest Gym", "Selftest Alpha Mobile"] && reordered == shown())
        for contract in made { model.context.delete(contract) }
        model.save()
    }

    /// S-048 Import a bank statement: tick, add, and a second import finds nothing new.
    static func runStatement(_ model: AppModel) {
        let file = FileManager.default.temporaryDirectory.appending(path: "keystone-selftest-statement.csv")
        try? Data(SeedData.statementCSV.utf8).write(to: file)
        let before = model.fetch(Entry.self).count
        model.readStatement(file)
        let review = model.statementReview
        check("S-048 a CSV statement lists its 7 bookings, all ticked", review?.rows.count == 7 && review?.ticked.count == 7)
        check("S-048 categories are guessed", review?.rows.first?.category == "Groceries"
              && review?.rows.first { $0.line.amount > 0 }?.category == "Salary")
        if let i = model.statementReview?.rows.firstIndex(where: { $0.line.text.contains("COOP") }) {
            model.statementReview?.rows[i].isTicked = false
        }
        let added = model.addStatement()
        check("S-048 Add puts the ticked bookings in as entries with their bank reference",
              added.count == 6 && model.fetch(Entry.self).count == before + 6 && added.allSatisfy { $0.bankReference != nil }
              && added.contains { $0.kind == .income && $0.amount == 7850 })
        model.readStatement(file)
        check("S-048 importing the same statement again finds only the one left out",
              model.statementReview?.duplicates == 6 && model.statementReview?.ticked.map(\.line.text) == ["COOP PRONTO BASEL"])
        model.statementReview = nil
        model.undoManager?.undo()
        check("S-048 Undo takes the imported entries out again", model.fetch(Entry.self).count == before)
        model.undoManager?.removeAllActions()
        model.notice = nil
        model.sidebar = .overview
    }

    /// S-047 File ▸ New: every item opens its form; ⇧⌘N follows the place.
    static func runNew(_ model: AppModel) {
        let member = Member(name: "Selftest New")
        let account = PensionAccount(name: "Selftest 3a", pillar: .pillar3a)
        account.member = member
        model.context.insert(member)
        model.context.insert(account)
        model.save()
        var missing: [String] = []
        for thing in NewThing.allCases where thing != .transfer || model.canCreate(.transfer) {
            model.closeForms()
            model.accountSheet = nil
            let focus = model.quickTaskFocus
            let notes = model.fetch(Note.self).count
            model.create(thing)
            let opened = switch thing {
            case .account: model.accountSheet != nil
            case .task: model.quickTaskFocus == focus + 1 && model.sidebar == .agenda
            case .shopping: model.wantsShoppingFocus && model.sidebar == .shopping
            case .note: model.fetch(Note.self).count == notes + 1 && model.sidebar == .notes
            default: model.isFormOpen
            }
            if !opened { missing.append(thing.rawValue) }
        }
        check("S-047 every item of File ▸ New opens its form (\(missing.isEmpty ? "all" : "not: " + missing.joined(separator: ", ")))",
              missing.isEmpty)
        model.closeForms()
        model.accountSheet = nil
        for note in model.fetch(Note.self) where note.title.isEmpty && note.body.isEmpty { model.context.delete(note) }
        model.sidebar = .documents
        check("S-047 ⇧⌘N on Documents is New Document…", model.mainNewThing == .document)
        model.show(.appointments)
        check("S-047 ⇧⌘N on Agenda ▸ Appointments is New Appointment", model.mainNewThing == .appointment)
        model.sidebar = .shopping
        check("S-087 ⇧⌘N on Shopping is Shopping Item", model.mainNewThing == .shopping)
        model.context.delete(account)
        model.context.delete(member)
        model.save()
        model.sidebar = .overview
    }

    /// S-046 Search everything: one made-up word in every area, found from one field.
    static func runSearch(_ model: AppModel) async {
        let word = "Quokkaville"
        let member = Member(name: "Selftest \(word)")
        let entry = Entry(summary: "\(word) rent", amount: 100, kind: .expense, date: .today)
        let document = Document(title: "Selftest letter", kind: .letter, date: .today)
        document.text = "Dear household, about \(word.lowercased()) …"
        let policy = InsurancePolicy(insurer: "\(word) Mutual", kind: .privateLiability)
        let contract = Contract(provider: "\(word) Fibre", kind: .internet)
        let task = TaskItem(title: "Call \(word)")
        let note = Note(title: "Trip", body: "Ideas for \(word)")
        let inserted: [any PersistentModel] = [member, entry, document, policy, contract, task, note]
        for item in inserted { model.context.insert(item) }
        model.save()
        model.focusSearch()
        model.searchText = word.lowercased()
        let kinds = Set(model.searchResults().map(\.kind))
        check("S-046 one search finds entries, documents by their text, policies, contracts, tasks, notes and people",
              kinds.isSuperset(of: [.entry, .document, .policy, .contract, .task, .note, .member]))
        model.searchText = "\(word) fibre"
        check("S-046 every word must match", model.searchResults().map(\.kind) == [.contract])
        model.clearSearch()
        check("S-046 Escape clears the search and the page comes back", !model.isSearching && model.searchResults().isEmpty)
        model.sidebar = .overview
        model.searchText = "\(word) rent"
        model.openFirstResult()
        check("S-046 Return opens the first result in its place", model.sidebar == .transactions && !model.isSearching
              && model.entryForm != nil && model.selection == [entry.persistentModelID])
        model.closeForms()
        for item in inserted { model.context.delete(item) }
        model.save()
        model.selection = []
        model.sidebar = .overview
    }
}
