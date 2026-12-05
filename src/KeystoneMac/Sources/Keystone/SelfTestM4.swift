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
        try? await Task.sleep(for: .seconds(0.8))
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
    }
}
