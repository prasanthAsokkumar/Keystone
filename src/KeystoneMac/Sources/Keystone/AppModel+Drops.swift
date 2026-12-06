import Foundation
import SwiftData
import SwiftUI
import KeystoneKit

/// What a drag inside Keystone carries (S-058): one "entry:<uuid>" or "document:<uuid>" line per row. Plain text puts a
/// real item on the drag pasteboard, which AppKit needs for every drag, so a drop outside the window is harmless.
enum DragPayload {
    static func text(_ prefix: String, _ ids: [UUID]) -> String {
        ids.map { "\(prefix):\($0.uuidString)" }.joined(separator: "\n")
    }

    static func ids(_ prefix: String, in texts: [String]) -> Set<UUID> {
        Set(texts.flatMap { $0.split(separator: "\n") }.compactMap { line -> UUID? in
            let parts = line.split(separator: ":", maxSplits: 1)
            guard parts.count == 2, parts[0] == prefix else { return nil }
            return UUID(uuidString: String(parts[1]))
        })
    }
}

extension EntryDropTarget {
    var title: LocalizedStringResource {
        switch self {
        case .income: "Income"
        case .expenses: "Expenses"
        case .recurring: "Recurring"
        case .insurance: "Insurance"
        case .taxes: "Taxes"
        }
    }
}

extension PaperSection {
    var title: LocalizedStringResource {
        switch self {
        case .auto: "By Its Type"
        case .insurance: "Insurance"
        case .taxes: "Taxes"
        case .general: "Documents"
        }
    }
}

extension SidebarItem {
    /// What an entry dropped on this sidebar place becomes; nil where entries can't go.
    var entryDropTarget: EntryDropTarget? {
        switch self {
        case .insurance: .insurance
        case .taxes: .taxes
        default: nil
        }
    }

    /// Where a document dropped on this sidebar place is listed; nil where documents can't go.
    var paperSection: PaperSection? {
        switch self {
        case .insurance: .insurance
        case .taxes: .taxes
        case .documents: .general
        default: nil
        }
    }

    var takesDrops: Bool { entryDropTarget != nil || paperSection != nil }
}

extension AppModel {
    /// A dragged row carries the whole selection when it is part of it, as in Finder.
    func dragText(entry id: PersistentIdentifier) -> String {
        let ids = selection.contains(id) ? Array(selection) : [id]
        return DragPayload.text("entry", ids.compactMap(entry).map(\.uuid))
    }

    func dragText(document id: PersistentIdentifier) -> String {
        let ids = documentSelection.contains(id) ? Array(documentSelection) : [id]
        return DragPayload.text("document", ids.compactMap(document).map(\.uuid))
    }

    /// A drop on a sidebar place: entries change category, documents the place that lists them.
    @discardableResult
    func drop(_ texts: [String], on place: SidebarItem) -> Bool {
        guard !isLocked else { return false }
        let entryIDs = DragPayload.ids("entry", in: texts)
        let documentIDs = DragPayload.ids("document", in: texts)
        if let target = place.entryDropTarget, !entryIDs.isEmpty {
            return move(fetch(Entry.self).filter { entryIDs.contains($0.uuid) }, to: target)
        }
        if let section = place.paperSection, !documentIDs.isEmpty {
            return move(fetch(Document.self).filter { documentIDs.contains($0.uuid) }, to: section)
        }
        return false
    }

    /// Moves entries to a tab or place (by drag or the Move To menu); Undo puts each back as it was.
    @discardableResult
    func move(_ entries: [Entry], to target: EntryDropTarget) -> Bool {
        let changes = entries.compactMap { entry -> (Entry, EntryShape, EntryShape)? in
            let before = EntryShape(kind: entry.kind, recurrence: entry.recurrence, category: entry.category)
            return Drops.entry(before, onto: target).map { (entry, before, $0) }
        }
        guard !changes.isEmpty else { return false }
        for (entry, _, after) in changes { entry.apply(after) }
        save()
        let name = String(localized: target.title)
        let text = changes.count == 1
            ? String(localized: "Moved “\(changes[0].0.summary)” to \(name).")
            : String(localized: "Moved \(changes.count) entries to \(name).")
        registerUndo(String(localized: "Move"), notice: text) { model in
            for (entry, before, _) in changes { entry.apply(before) }
            model.save()
        }
        return true
    }

    /// Lists documents under Insurance, Taxes or only Documents, whatever their type and title suggest.
    @discardableResult
    func move(_ documents: [Document], to section: PaperSection) -> Bool {
        let changes = documents.filter { $0.section != section }.map { ($0, $0.section) }
        guard !changes.isEmpty else { return false }
        for (document, _) in changes { document.section = section }
        save()
        let name = String(localized: section.title)
        let text = changes.count == 1
            ? String(localized: "“\(changes[0].0.title)” is now listed under \(name).")
            : String(localized: "\(changes.count) documents are now listed under \(name).")
        registerUndo(String(localized: "Move"), notice: text) { model in
            for (document, before) in changes { document.section = before }
            model.save()
        }
        return true
    }

    /// Gives documents to another member (nil: shared) and files them in that member's folder.
    func give(_ documents: [Document], to member: Member?) {
        let changes = documents.filter { $0.member != member }.map { ($0, $0.member) }
        guard !changes.isEmpty else { return }
        var failed: [String] = []
        for (document, _) in changes {
            if !refile(document, member: member) { failed.append(document.title) }
        }
        save()
        if let first = failed.first {
            notice = Notice(text: String(localized: "Keystone could not move “\(first)” to its new folder. It stays where it was."))
            return
        }
        let title = changes[0].0.title
        let text = switch (member?.name, changes.count) {
        case (let name?, 1): String(localized: "“\(title)” is now \(name)’s, filed in their folder.")
        case (let name?, let count): String(localized: "\(count) documents are now \(name)’s, filed in their folder.")
        case (nil, 1): String(localized: "“\(title)” is now shared, filed in the Household folder.")
        case (nil, let count): String(localized: "\(count) documents are now shared, filed in the Household folder.")
        }
        registerUndo(String(localized: "Change Member"), notice: text) { model in
            for (document, before) in changes { _ = model.refile(document, member: before) }
            model.save()
        }
    }

    /// Sets the member and moves the file into their folder; on a filing error nothing changes.
    private func refile(_ document: Document, member: Member?) -> Bool {
        if !document.path.isEmpty, filer.exists(document.path) {
            guard let path = try? filer.refile(document.path, kind: document.kind, title: document.title,
                                               date: document.date, person: member?.name) else { return false }
            document.path = path
        }
        document.member = member
        return true
    }

    /// A task dropped on another due the same day takes its place; other drops are refused.
    @discardableResult
    func dropTask(_ key: String, onto target: TaskItem, in shown: [TaskItem]) -> Bool {
        guard let moving = shown.first(where: { $0.dragKey == key }), moving !== target,
              Drops.canReorderTasks(due: moving.due, onto: target.due, bothOpen: !moving.isDone && !target.isDone)
        else { return false }
        let group = shown.filter { !$0.isDone && $0.due == target.due }
        move(key, onto: target, in: group)
        return true
    }
}

private extension Entry {
    func apply(_ shape: EntryShape) {
        kind = shape.kind
        recurrence = shape.recurrence
        category = shape.category
    }
}
