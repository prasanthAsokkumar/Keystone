import SwiftData
import SwiftUI
import KeystoneKit

/// Notes (S-050): the list with search and project on the left, the open note on the right, saved as you type.
struct NotesPage: View {
    @Environment(AppModel.self) private var model
    @Query private var notes: [Note]

    var body: some View {
        Group {
            if notes.isEmpty {
                ContentUnavailableView {
                    Label("No Notes", systemImage: "note.text")
                } description: {
                    Text("Write down an idea, a plan or what to ask next time.")
                } actions: {
                    Button("New Note") { model.newNote() }
                        .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HStack(spacing: 0) {
                    NoteList(notes: notes)
                        .frame(width: Layout.noteListWidth)
                    Divider()
                    if let note = model.note(model.noteSelection) {
                        NoteEditor(note: note)
                            .id(note.persistentModelID)
                    } else {
                        ContentUnavailableView {
                            Label("No Note Open", systemImage: "note.text")
                        } description: {
                            Text("Pick a note on the left, or start a new one.")
                        } actions: {
                            Button("New Note") { model.newNote() }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
        }
        .navigationTitle("Notes")
        .navigationSubtitle(notes.isEmpty ? Text("") : Text(Formats.inflected(AttributedString(localized: "^[\(notes.count) note](inflect: true)"))))
        .toolbar {
            ToolbarItem {
                Button("New Note", systemImage: "square.and.pencil") { model.newNote() }
                    .help("Start a new note")
            }
        }
        .onChange(of: model.noteSelection) { model.saveNotesNow() }
    }
}

private struct NoteList: View {
    @Environment(AppModel.self) private var model
    let notes: [Note]

    var body: some View {
        @Bindable var model = model
        let projects = model.noteProjects
        let shown = AppModel.orderedNotes(notes.filter { note in
            note.matches(model.noteSearch) && (model.noteProject.map { note.project == $0 } ?? true)
        })
        VStack(alignment: .leading, spacing: 0) {
            VStack(spacing: Space.sm) {
                TextField("Search Notes", text: $model.noteSearch, prompt: Text("Search notes"))
                    .textFieldStyle(.roundedBorder)
                Picker("Project", selection: $model.noteProject) {
                    Text("All Projects").tag(String?.none)
                    if !projects.isEmpty { Divider() }
                    ForEach(projects, id: \.self) { Text($0).tag(String?.some($0)) }
                }
                .labelsHidden()
                .fixedSize()
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(Space.md)
            Divider()
            if shown.isEmpty {
                ContentUnavailableView.search(text: model.noteSearch)
                    .frame(maxHeight: .infinity)
            } else {
                List(selection: $model.noteSelection) {
                    ForEach(shown) { note in
                        NoteRow(note: note)
                            .tag(note.persistentModelID)
                            .contextMenu {
                                Button(note.isPinned ? "Unpin" : "Pin") { model.togglePin(note) }
                                Divider()
                                Button("Delete", role: .destructive) { model.delete(note) }
                            }
                    }
                }
                .listStyle(.inset)
                .onDeleteCommand { if let note = model.note(model.noteSelection) { model.delete(note) } }
            }
        }
    }
}

private struct NoteRow: View {
    let note: Note

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            HStack(alignment: .firstTextBaseline, spacing: Space.xs) {
                Text(note.shownTitle).font(.headline).lineLimit(1)
                    .foregroundStyle(note.title.isEmpty ? .secondary : .primary)
                Spacer(minLength: Space.sm)
                if note.isPinned {
                    Image(systemName: "pin.fill").font(.caption).foregroundStyle(Palette.accentText)
                        .accessibilityLabel("Pinned")
                }
                Text(when).font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
            if !note.preview.isEmpty {
                Text(note.preview).font(.callout).foregroundStyle(.secondary).lineLimit(2)
            }
            if !note.project.isEmpty {
                Chip(text: note.project, tint: Palette.accentText)
            }
        }
        .padding(.vertical, Space.xs)
    }

    /// The time today, the date otherwise.
    private var when: String {
        Calendar.current.isDateInToday(note.updatedAt)
            ? note.updatedAt.formatted(date: .omitted, time: .shortened)
            : Formats.date(Day(note.updatedAt))
    }
}

/// The open note. Every change goes into the note at once; `noteChanged` saves it a moment later.
private struct NoteEditor: View {
    @Environment(AppModel.self) private var model
    let note: Note
    @FocusState private var titleFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Space.md) {
            HStack(alignment: .firstTextBaseline, spacing: Space.sm) {
                TextField("Title", text: binding(\.title), prompt: Text("Title"))
                    .textFieldStyle(.plain)
                    .font(.title2.weight(.semibold))
                    .focused($titleFocused)
                Button(note.isPinned ? "Unpin" : "Pin", systemImage: note.isPinned ? "pin.fill" : "pin") { model.togglePin(note) }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help(note.isPinned ? "Unpin this note" : "Pin this note to the top of the list")
            }
            HStack(spacing: Space.sm) {
                Image(systemName: "folder").foregroundStyle(.secondary)
                TextField("Project", text: binding(\.project), prompt: Text("No project"))
                    .textFieldStyle(.plain)
                    .textInputSuggestions(model.noteProjects.filter { $0 != note.project }, id: \.self) { Text($0) }
                    .frame(maxWidth: Layout.filterSearchWidth)
                Spacer()
                Text("Edited \(note.updatedAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Divider()
            TextEditor(text: binding(\.body))
                .font(.body)
                .textEditorStyle(.plain)
                .scrollContentBackground(.hidden)
                .accessibilityLabel("Note")
        }
        .padding(Space.margin)
        .onAppear { if model.noteFocus > 0 && note.title.isEmpty && note.body.isEmpty { titleFocused = true } }
        .onChange(of: model.noteFocus) { titleFocused = true }
    }

    private func binding(_ path: ReferenceWritableKeyPath<Note, String>) -> Binding<String> {
        Binding(get: { note[keyPath: path] }, set: { value in
            note[keyPath: path] = value
            model.noteChanged(note)
        })
    }
}
