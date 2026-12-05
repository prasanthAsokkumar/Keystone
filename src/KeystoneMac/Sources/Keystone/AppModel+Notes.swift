import AppKit
import Foundation
import SwiftData
import KeystoneKit

extension AppModel {
    func note(_ id: PersistentIdentifier?) -> Note? { id.flatMap { context.model(for: $0) as? Note } }

    /// Pinned first, then the latest change first.
    nonisolated static func orderedNotes(_ notes: [Note]) -> [Note] {
        notes.sorted { a, b in a.isPinned != b.isPinned ? a.isPinned : a.updatedAt > b.updatedAt }
    }

    /// The projects in use, by name.
    var noteProjects: [String] {
        Array(Set(fetch(Note.self).map(\.project).filter { !$0.isEmpty })).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// File ▸ New ▸ Note: an empty note in the project shown, open with the cursor in its title.
    @discardableResult
    func newNote() -> Note {
        closeForms()
        sidebar = .notes
        let note = Note(project: noteProject ?? "")
        context.insert(note)
        save()
        noteSearch = ""
        noteSelection = note.persistentModelID
        noteFocus += 1
        return note
    }

    /// Typing changes the note at once; the save follows a moment later, so every keystroke isn't a write.
    func noteChanged(_ note: Note) {
        note.updatedAt = .now
        noteSaveTask?.cancel()
        noteSaveTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(0.5))
            guard !Task.isCancelled else { return }
            self?.save()
        }
    }

    /// Saves what is still waiting: before quitting, or when another note opens.
    func saveNotesNow() {
        guard noteSaveTask != nil else { return }
        noteSaveTask?.cancel()
        noteSaveTask = nil
        save()
    }

    func togglePin(_ note: Note) {
        note.isPinned.toggle()
        save()
    }

    func delete(_ note: Note) {
        if noteSelection == note.persistentModelID { noteSelection = nil }
        let c = (note.title, note.body, note.project, note.isPinned, note.createdAt, note.updatedAt)
        context.delete(note)
        save()
        let title = c.0.isEmpty ? String(localized: "New Note") : c.0
        registerUndo(String(localized: "Delete Note"), notice: String(localized: "Deleted “\(title)”")) { model in
            let n = Note(title: c.0, body: c.1, project: c.2)
            n.isPinned = c.3; n.createdAt = c.4; n.updatedAt = c.5
            model.context.insert(n)
            model.save()
            model.noteSelection = n.persistentModelID
            model.notice = nil
        }
    }

    /// Quitting mid-sentence keeps the sentence.
    func saveNotesWhenQuitting() {
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.saveNotesNow() }
        }
    }
}

extension Note {
    /// What the list shows when the title is empty.
    var shownTitle: String { title.isEmpty ? String(localized: "New Note") : title }

    /// The first line of the text, for the list.
    var preview: String {
        body.split(whereSeparator: \.isNewline).first.map { String($0).trimmingCharacters(in: .whitespaces) } ?? ""
    }

    func matches(_ search: String) -> Bool {
        search.isEmpty || title.localizedStandardContains(search) || body.localizedStandardContains(search)
            || project.localizedStandardContains(search)
    }
}
