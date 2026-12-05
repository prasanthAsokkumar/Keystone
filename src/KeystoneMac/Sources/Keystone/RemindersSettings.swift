import AppKit
import SwiftData
import SwiftUI
import KeystoneKit

/// Settings ▸ Reminders & Calendar: notifications for what's due (S-045) and the calendar appointments sync with (S-044).
struct RemindersSettings: View {
    @Environment(AppModel.self) private var model
    @Query private var settings: [HouseholdSettings]
    @State private var choices: [CalendarChoice] = []
    @State private var refused = false
    /// How many coming reminders the list shows; all of them are scheduled.
    private let shown = 6

    var body: some View {
        let chosen = settings.first?.syncCalendarID ?? ""
        let on = settings.first?.remindersOn ?? false
        Section {
            Toggle("Remind Me", isOn: Binding(get: { on }, set: { value in
                Task { refused = !(await model.setReminders(on: value)) }
            }))
            Picker("At", selection: Binding(get: { settings.first?.reminderHour ?? 8 }, set: { hour in
                model.settings.reminderHour = hour
                model.save()
            })) {
                ForEach(5..<23, id: \.self) { hour in
                    Text(Reminders.at(.today, hour: hour).formatted(date: .omitted, time: .shortened)).tag(hour)
                }
            }
            .disabled(!on)
            if refused {
                Label("macOS doesn’t allow Keystone’s notifications. Allow them in System Settings ▸ Notifications ▸ Keystone.",
                      systemImage: "exclamationmark.triangle")
                    .foregroundStyle(Tone.warning)
            }
            if on {
                if model.plannedReminders.isEmpty {
                    Text("Nothing to remind you of yet.").foregroundStyle(.secondary)
                }
                ForEach(model.plannedReminders.prefix(shown)) { reminder in
                    LabeledContent {
                        Text("\(reminder.at.formatted(.dateTime.day().month(.abbreviated))), \(reminder.at.formatted(date: .omitted, time: .shortened))")
                            .monospacedDigit()
                    } label: {
                        Text(reminder.title)
                        if !reminder.body.isEmpty { Text(reminder.body) }
                    }
                }
                if model.plannedReminders.count > shown {
                    Text("and \(model.plannedReminders.count - shown) more").foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Reminders")
        } footer: {
            Text("Bills the day before and on the day, tasks, notice deadlines 30 and 7 days ahead, important dates, warranties, medicines, doctor’s certificates and pillar 3a, as notifications at this time; appointments at their own reminder.")
                .font(.footnote).foregroundStyle(.secondary)
        }
        .task { await model.updateReminders() }
        Section {
            Picker("Sync Appointments With", selection: Binding(get: { chosen }, set: { id in
                Task { await model.useCalendar(id.isEmpty ? nil : id); choices = model.calendarStore.calendars() }
            })) {
                Text("Don’t Sync").tag("")
                if !choices.isEmpty { Divider() }
                ForEach(choices) { choice in
                    Text("\(choice.title) (\(choice.source))").tag(choice.id)
                }
            }
            if choices.isEmpty && !model.calendarStore.hasAccess {
                HStack {
                    Text("Keystone asks for access to your calendars first.").foregroundStyle(.secondary)
                    Spacer()
                    Button("Allow Access…") {
                        Task {
                            _ = await model.calendarStore.requestAccess()
                            choices = model.calendarStore.calendars()
                        }
                    }
                }
            }
            if !chosen.isEmpty {
                LabeledContent("Last Synced") {
                    Text(model.lastCalendarSync.map { $0.formatted(date: .omitted, time: .shortened) } ?? String(localized: "Not yet"))
                }
                HStack {
                    Spacer()
                    Button("Sync Now") { model.syncCalendar() }
                }
            }
            if let error = model.calendarSyncError {
                Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(Tone.warning)
                if !model.calendarStore.hasAccess {
                    Button("Open Privacy Settings") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                }
            }
        } header: {
            Text("Calendar")
        } footer: {
            Text("Appointments from 30 days ago to a year ahead go both ways: added, changed or deleted on either side. When both changed, the later change wins. Calendar on your iPhone syncs through the same account.")
                .font(.footnote).foregroundStyle(.secondary)
        }
        .onAppear { choices = model.calendarStore.calendars() }
    }
}
