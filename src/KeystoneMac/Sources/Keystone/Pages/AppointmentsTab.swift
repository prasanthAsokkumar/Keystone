import SwiftData
import SwiftUI
import KeystoneKit

/// Agenda ▸ Appointments (S-043): the next one, the calendar link (S-044), and the list.
struct AppointmentsTab: View {
    @Environment(AppModel.self) private var model
    @Query private var appointments: [Appointment]

    var body: some View {
        @Bindable var model = model
        let now = Date.now
        let inView = appointments.filter { model.inView($0.member) }
        let upcoming = inView.filter { !$0.time.hasPassed(now: now) }.sorted { $0.start < $1.start }
        let shown = shownAppointments(inView, now: now)
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: Space.lg) {
                HStack(alignment: .top, spacing: Space.lg) {
                    DashboardCard("Next Appointment") {
                        if let next = upcoming.first {
                            Text(next.title).font(.title2.weight(.semibold))
                            Text([next.whenText, next.place].filter { !$0.isEmpty }.joined(separator: " · "))
                                .foregroundStyle(.secondary)
                        } else {
                            Text("Nothing planned.").foregroundStyle(.secondary)
                        }
                    }
                    if !model.isRestricted { CalendarCard() }
                }
                .gridProbe("tiles", area: "appointments")
                HStack(spacing: Space.sm) {
                    TextField("Search Appointments", text: $model.appointmentSearch, prompt: Text("Search appointments"))
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: Layout.filterSearchWidth)
                    Picker("Show", selection: $model.appointmentFilter) {
                        ForEach(AppointmentFilter.allCases) { Text($0.title).tag($0) }
                    }
                    .labelsHidden()
                    .fixedSize()
                    Spacer()
                    Text("\(upcoming.count) coming up").font(.callout).foregroundStyle(.secondary).monospacedDigit()
                }
                .gridProbe("filters", area: "appointments")
            }
            .padding(Space.margin)
            .gridArea("appointments")
            Divider()
            if shown.isEmpty {
                ContentUnavailableView {
                    Label(inView.isEmpty ? "No Upcoming Appointments" : "Nothing Here", systemImage: "calendar")
                } description: {
                    Text(inView.isEmpty ? "Doctor’s visits, meetings at school, viewings: anything with a time." : "No appointments match the search or filter.")
                } actions: {
                    if inView.isEmpty { Button("New Appointment") { model.newAppointment() } }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(shown) { appointment in
                        AppointmentRow(appointment: appointment, now: now)
                    }
                }
                .listStyle(.inset)
                .alternatingRowBackgrounds(.disabled)
            }
        }
    }

    private func shownAppointments(_ all: [Appointment], now: Date) -> [Appointment] {
        let words = model.appointmentSearch.split(separator: " ")
        let matching = all.filter { a in
            words.allSatisfy { a.title.localizedCaseInsensitiveContains($0) || a.place.localizedCaseInsensitiveContains($0)
                || a.notes.localizedCaseInsensitiveContains($0) }
        }
        switch model.appointmentFilter {
        case .upcoming: return matching.filter { !$0.time.hasPassed(now: now) }.sorted { $0.start < $1.start }
        case .past: return matching.filter { $0.time.hasPassed(now: now) }.sorted { $0.start > $1.start }
        case .all: return matching.sorted { $0.start > $1.start }
        }
    }
}

private struct AppointmentRow: View {
    @Environment(AppModel.self) private var model
    let appointment: Appointment
    let now: Date

    var body: some View {
        HStack(alignment: .center, spacing: Space.md) {
            VStack(spacing: 0) {
                Text(appointment.start.formatted(.dateTime.day())).font(.title3.weight(.semibold)).monospacedDigit()
                Text(appointment.start.formatted(.dateTime.month(.abbreviated)).uppercased()).font(.caption2).foregroundStyle(.secondary)
            }
            .frame(width: Layout.dateBadgeSize, height: Layout.dateBadgeSize)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: Radius.sm))
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(appointment.title).font(.body.weight(.medium))
                Text(appointment.whenText).font(.callout).foregroundStyle(.secondary)
                if !appointment.place.isEmpty {
                    Label(appointment.place, systemImage: "mappin.and.ellipse").font(.callout).foregroundStyle(.secondary)
                }
            }
            Spacer()
            if appointment.remindMinutesBefore != nil {
                Image(systemName: "bell").foregroundStyle(.secondary).help("Reminder on")
            }
            Chip(text: appointment.member?.name ?? String(localized: "Shared"), tint: appointment.member == nil ? nil : Palette.accentText)
        }
        .padding(.vertical, Space.xs)
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
        .opacity(appointment.time.hasPassed(now: now) ? 0.6 : 1)
        .contentShape(.rect)
        .onTapGesture(count: 2) { model.edit(appointment) }
        .contextMenu {
            Button("Edit") { model.edit(appointment) }
            Divider()
            Button("Delete", role: .destructive) { model.delete(appointment) }
        }
        .listRowBackground(model.highlighted == appointment.persistentModelID ? Palette.accent.opacity(0.12) : nil)
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "Edit") { model.edit(appointment) }
    }
}

/// New Appointment / Edit Appointment, in the inspector (S-043).
struct AppointmentForm: View {
    @Environment(AppModel.self) private var model
    @Query(sort: \Member.createdAt) private var members: [Member]
    @FocusState private var titleFocused: Bool

    var body: some View {
        if let draft = model.appointmentForm {
            form(draft)
        }
    }

    private func form(_ draft: AppointmentDraft) -> some View {
        let binding = Binding { model.appointmentForm ?? draft } set: { model.appointmentForm = $0 }
        return Form {
            Section {
                TextField("What", text: binding.title, prompt: Text("Like Dentist check-up"))
                    .focused($titleFocused)
                FormError(text: draft.titleError, shown: draft.showErrors)
                DatePicker(draft.isAllDay ? "First Day" : "Date", selection: binding.day, displayedComponents: .date)
                Toggle("All Day", isOn: binding.isAllDay)
                if draft.isAllDay {
                    Toggle("Several Days", isOn: binding.hasLastDay)
                    if draft.hasLastDay {
                        DatePicker("Last Day", selection: binding.lastDay, displayedComponents: .date)
                    }
                } else {
                    DatePicker("From", selection: binding.from, displayedComponents: .hourAndMinute)
                    DatePicker("Until", selection: binding.until, displayedComponents: .hourAndMinute)
                }
                FormError(text: draft.timeError, shown: draft.showErrors)
                Picker("Who", selection: binding.member) {
                    if !model.isRestricted { Text("Shared").tag(PersistentIdentifier?.none) }
                    ForEach(model.visible(members)) { Text($0.name).tag(PersistentIdentifier?.some($0.persistentModelID)) }
                }
                TextField("Where", text: binding.place, prompt: Text("Like Dental practice, Bahnhofstrasse 12"))
                Picker("Remind Me", selection: binding.reminder) {
                    ForEach(ReminderLead.allCases) { Text($0.title).tag($0) }
                }
                TextField("Notes", text: binding.notes, prompt: Text("Like bring the insurance card"), axis: .vertical)
                    .lineLimit(2...6)
            } header: {
                Text(draft.editing == nil ? "New Appointment" : "Edit Appointment")
            } footer: {
                if draft.isAllDay && draft.reminder != .none {
                    Text("For an all-day appointment the reminder counts from 08:00 on its day.")
                }
            }
            Section {
                FormButtons(isNew: draft.editing == nil,
                            delete: { if let appointment = model.appointment(draft.editing) { model.delete(appointment) } },
                            cancel: { model.appointmentForm = nil },
                            save: { model.saveAppointmentForm() })
            }
        }
        .formStyle(.grouped)
        .onChange(of: draft.editing, initial: true) { if draft.title.isEmpty { titleFocused = true } }
    }
}

/// Whether appointments sync with the Calendar app, and the way to set it up (S-044).
private struct CalendarCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openSettings) private var openSettings
    @Query private var settings: [HouseholdSettings]

    var body: some View {
        let synced = !(settings.first?.syncCalendarID.isEmpty ?? true)
        DashboardCard("Calendar") {
            Group {
            if synced {
                Button("Sync Now") { model.syncCalendar() }
                    .help("Sync with Calendar now (Control-Command-S)")
            } else {
                Button("Set Up…") {
                    model.settingsTab = .reminders
                    openSettings()
                }
                .help("Choose a calendar in Settings")
            }
            }
            .controlSize(.small)
        } content: {
            if synced {
                Text("In step with “\(model.syncCalendarName ?? String(localized: "your calendar"))”").font(.body.weight(.medium))
                Text(model.calendarSyncError ?? model.lastCalendarSync.map {
                    String(localized: "Last synced at \($0.formatted(date: .omitted, time: .shortened)).")
                } ?? String(localized: "Syncs when something changes on either side."))
                .foregroundStyle(model.calendarSyncError == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(Tone.warning))
                .lineLimit(3)
            } else {
                Text("Not synced with your calendar").font(.body.weight(.medium))
                Text("Calendar sync brings appointments from the Calendar app and your iPhone in, and sends these there.")
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }
        }
    }
}
