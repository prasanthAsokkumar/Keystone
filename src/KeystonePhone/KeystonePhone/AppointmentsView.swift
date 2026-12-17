import SwiftUI
import KeystoneKit

/// Every appointment to come, by month; a tap changes one (S-076).
struct AppointmentsView: View {
    @Environment(PhoneStore.self) private var store
    @State private var deleting: PhoneSnapshot.Meeting?

    var body: some View {
        let data = store.data, all = data.upcoming(), canEdit = data.takesAppointments == true
        NavigationStack {
            List {
                ForEach(months(all), id: \.first?.id) { month in
                    Section {
                        ForEach(month) { meeting in
                            if canEdit {
                                Button { store.adding = .appointment(meeting) } label: { AppointmentRow(meeting: meeting, showsOwner: data.isAdmin) }
                                    .buttonStyle(.plain)
                                    .swipeActions { Button("Delete", systemImage: "trash") { deleting = meeting }.tint(.red) }
                            } else {
                                AppointmentRow(meeting: meeting, showsOwner: data.isAdmin)
                            }
                        }
                    } header: {
                        if let first = month.first { Text(max(first.time().start, .now).formatted(.dateTime.month(.wide).year())) }
                    }
                }
                if !all.isEmpty, !canEdit { OldMacNote() }
            }
            .overlay {
                if all.isEmpty {
                    ContentUnavailableView {
                        Label("No Appointments", systemImage: "calendar")
                    } description: {
                        if canEdit { Text("Appointments added here or on the Mac show here.") } else { OldMacNote() }
                    } actions: {
                        if canEdit { Button("Add Appointment") { store.adding = .appointment(nil) }.buttonStyle(.borderedProminent) }
                    }
                }
            }
            .navigationTitle("Appointments")
            .refreshable { await store.sync() }
            .phoneToolbar()
            .deletesAppointment($deleting) {}
        }
    }

    /// One that has already begun belongs to this month.
    private func months(_ all: [PhoneSnapshot.Meeting]) -> [[PhoneSnapshot.Meeting]] {
        let month = { (meeting: PhoneSnapshot.Meeting) in Calendar.current.dateComponents([.year, .month], from: max(meeting.time().start, .now)) }
        return all.reduce(into: []) { groups, meeting in
            if let last = groups.last?.last, month(last) == month(meeting) { groups[groups.count - 1].append(meeting) } else { groups.append([meeting]) }
        }
    }
}

private struct OldMacNote: View {
    var body: some View {
        Text("To add or change appointments here, update Keystone on the Mac.").font(.footnote).foregroundStyle(.secondary)
    }
}

private struct AppointmentRow: View {
    let meeting: PhoneSnapshot.Meeting
    let showsOwner: Bool

    var body: some View {
        let time = meeting.time()
        HStack(spacing: 12) {
            VStack(spacing: 0) {
                Text(time.start.formatted(.dateTime.day())).font(.title3.weight(.semibold)).monospacedDigit()
                Text(time.start.formatted(.dateTime.weekday(.abbreviated))).font(.caption).foregroundStyle(.secondary)
            }
            .frame(width: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(meeting.title)
                Text([when(time), showsOwner ? meeting.owner ?? String(localized: "Shared") : nil].compactMap { $0 }.joined(separator: " · "))
                    .font(.subheadline).foregroundStyle(.secondary)
                if !meeting.place.isEmpty { Text(meeting.place).font(.subheadline).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 0)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private func when(_ time: AppointmentTime) -> String {
        let oneDay = Calendar.current.isDate(time.start, inSameDayAs: time.end)
        if time.isAllDay { return oneDay ? String(localized: "All day") : String(localized: "All day until \(Day(time.end).text)") }
        let from = time.start.formatted(date: .omitted, time: .shortened), until = time.end.formatted(date: .omitted, time: .shortened)
        return oneDay ? "\(from)–\(until)" : "\(from) – \(Day(time.end).text), \(until)"
    }
}

/// New Appointment, or one to change. Short titles: the German buttons beside them are long.
struct AppointmentForm: View {
    @Environment(PhoneStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let editing: PhoneSnapshot.Meeting?
    @State private var title: String
    @State private var place: String
    @State private var notes: String
    @State private var isAllDay: Bool
    @State private var start: Date
    @State private var end: Date
    @State private var person: String?
    @State private var reminder: ReminderLead
    @State private var deleting: PhoneSnapshot.Meeting?
    @FocusState private var titleFocused: Bool

    init(editing: PhoneSnapshot.Meeting?) {
        self.editing = editing
        // A new one, or one that was all day, starts at the next full hour.
        let calendar = Calendar.current, hour = calendar.dateInterval(of: .hour, for: .now)?.end ?? .now
        let time = editing?.time() ?? AppointmentTime(start: hour, end: hour.addingTimeInterval(3600), isAllDay: false)
        _title = State(initialValue: editing?.title ?? "")
        _place = State(initialValue: editing?.place ?? "")
        _notes = State(initialValue: editing?.notes ?? "")
        _isAllDay = State(initialValue: time.isAllDay)
        _start = State(initialValue: time.start)
        _end = State(initialValue: time.end)
        _person = State(initialValue: editing?.person)
        _reminder = State(initialValue: editing.map { ReminderLead(minutes: $0.remind) } ?? .oneHour)
    }

    private var change: PhoneChange {
        var change = PhoneChange(kind: editing == nil ? .appointment : .appointmentChanged, target: editing?.id,
                                 title: title.trimmingCharacters(in: .whitespacesAndNewlines), person: person)
        change.isAllDay = isAllDay
        if isAllDay { change.day = Day(start); change.lastDay = Day(end) } else { change.start = start; change.end = end }
        change.place = place.trimmingCharacters(in: .whitespaces)
        change.notes = notes
        change.remind = reminder.minutes
        return change
    }

    var body: some View {
        let data = store.data, change = change
        NavigationStack {
            Form {
                Section {
                    TextField("What", text: $title, prompt: Text("What, like Dentist check-up")).focused($titleFocused)
                    TextField("Where", text: $place, prompt: Text("Where"))
                }
                Section {
                    Toggle("All Day", isOn: $isAllDay.animation())
                    DatePicker("Starts", selection: $start, displayedComponents: isAllDay ? .date : [.date, .hourAndMinute])
                    DatePicker("Ends", selection: $end, displayedComponents: isAllDay ? .date : [.date, .hourAndMinute])
                } footer: {
                    if change.time() == nil { Text("It has to end after it starts.").foregroundStyle(.red) }
                }
                Section {
                    if data.isAdmin { PersonPicker(people: data.people, person: $person) }
                    Picker("Reminder on the Mac", selection: $reminder) { ForEach(ReminderLead.allCases) { Text($0.title).tag($0) } }
                }
                Section { TextField("Notes", text: $notes, prompt: Text("Notes"), axis: .vertical).lineLimit(2...6) }
                if let editing {
                    Button("Delete Appointment", role: .destructive) { deleting = editing }.frame(maxWidth: .infinity)
                }
            }
            .navigationTitle(editing == nil ? "New Appointment" : "Appointment")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(editing == nil ? "Add" : "Save") {
                        store.add(change)
                        dismiss()
                    }
                    .disabled(change.title?.isEmpty != false || change.time() == nil)
                }
            }
            // Moving the start moves the end along, as in Calendar.
            .onChange(of: start) { old, new in end += new.timeIntervalSince(old) }
            .onChange(of: isAllDay) { if !isAllDay, end <= start { setHours() } }
            .onAppear { if editing == nil { titleFocused = true } }
            .deletesAppointment($deleting) { dismiss() }
        }
    }

    /// From a whole day to a time: the next full hour, for an hour.
    private func setHours() {
        let calendar = Calendar.current, hour = calendar.component(.hour, from: .now)
        let from = calendar.date(bySettingHour: min(hour + 1, 22), minute: 0, second: 0, of: start) ?? start
        // The end follows the start's move by itself.
        end = start.addingTimeInterval(3600)
        start = from
    }
}

extension View {
    /// Asks before deleting: the phone has no Undo.
    fileprivate func deletesAppointment(_ meeting: Binding<PhoneSnapshot.Meeting?>, done: @escaping () -> Void) -> some View {
        modifier(DeleteQuestion(meeting: meeting, done: done))
    }
}

private struct DeleteQuestion: ViewModifier {
    @Environment(PhoneStore.self) private var store
    @Binding var meeting: PhoneSnapshot.Meeting?
    let done: () -> Void

    func body(content: Content) -> some View {
        content.alert("Delete “\(meeting?.title ?? "")”?", isPresented: Binding { meeting != nil } set: { if !$0 { meeting = nil } }, presenting: meeting) { meeting in
            Button("Delete", role: .destructive) {
                withAnimation { store.add(PhoneChange(kind: .appointmentDeleted, target: meeting.id)) }
                done()
            }
            Button("Cancel", role: .cancel) {}
        } message: { _ in Text("It is deleted on the Mac too, and in the calendar it syncs with.") }
    }
}
