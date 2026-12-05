import AppKit
import SwiftData
import SwiftUI

/// Settings ▸ Reminders & Calendar: the calendar appointments sync with (S-044). Reminders join with S-045.
struct RemindersSettings: View {
    @Environment(AppModel.self) private var model
    @Query private var settings: [HouseholdSettings]
    @State private var choices: [CalendarChoice] = []

    var body: some View {
        let chosen = settings.first?.syncCalendarID ?? ""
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
