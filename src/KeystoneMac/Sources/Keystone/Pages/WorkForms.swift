import SwiftData
import SwiftUI
import KeystoneKit

/// Add Job / Edit Job, in the inspector (S-036): whom to tell when ill, by when, and from which day a certificate is due.
struct EmploymentForm: View {
    @Environment(AppModel.self) private var model
    @Query(sort: \Member.createdAt) private var members: [Member]
    @FocusState private var employerFocused: Bool

    var body: some View {
        if let draft = model.jobForm {
            form(draft)
        }
    }

    private func form(_ draft: EmploymentDraft) -> some View {
        let binding = Binding { model.jobForm ?? draft } set: { model.jobForm = $0 }
        return Form {
            Section(draft.editing == nil ? "Add Job" : "Edit Job") {
                TextField("Employer", text: binding.employer, prompt: Text("Like Universitätsspital Basel"))
                    .focused($employerFocused)
                FormError(text: draft.employerError, shown: draft.showErrors)
                Picker("Member", selection: binding.member) {
                    ForEach(members) { Text($0.name).tag(PersistentIdentifier?.some($0.persistentModelID)) }
                }
                TextField("Role", text: binding.role, prompt: Text("Like nurse"))
                Stepper(value: binding.workload, in: 10...100, step: 10) {
                    LabeledContent("Workload", value: "\(draft.workload)%")
                }
            }
            Section("Manager") {
                TextField("Name", text: binding.managerName, prompt: Text("Optional"))
                TextField("Phone", text: binding.managerPhone, prompt: Text("Optional"))
                TextField("Email", text: binding.managerEmail, prompt: Text("Optional"))
            }
            Section {
                Picker("Tell Them", selection: binding.reportBy) {
                    Text("By Phone").tag(SickReportChannel.phone)
                    Text("By Email").tag(SickReportChannel.email)
                    Text("By Text Message").tag(SickReportChannel.text)
                    Text("In the Staff Portal or App").tag(SickReportChannel.portal)
                }
                Toggle("By a Time", isOn: binding.hasReportTime)
                if draft.hasReportTime {
                    DatePicker("Before", selection: binding.reportBefore, displayedComponents: .hourAndMinute)
                }
                Stepper(value: binding.certificateFromDay, in: 1...10) {
                    LabeledContent("Doctor’s Certificate From Day", value: "\(draft.certificateFromDay)")
                }
            } header: {
                Text("When Ill or After an Accident")
            } footer: {
                Text("Often the 3rd or 4th day; the contract or staff rules say which.")
            }
            Section {
                DisclosureGroup("More Details", isExpanded: binding.moreOpen) {
                    TextField("HR Name", text: binding.hrName, prompt: Text("Optional"))
                    TextField("HR Phone", text: binding.hrPhone, prompt: Text("Optional"))
                    TextField("HR Email", text: binding.hrEmail, prompt: Text("Optional"))
                    TextField("Main Number", text: binding.phone, prompt: Text("Optional"))
                    TextField("Sick Pay Insurer", text: binding.sickPayInsurer, prompt: Text("Krankentaggeld, if any"))
                    TextField("Accident Insurer", text: binding.accidentInsurer, prompt: Text("Like Suva"))
                    Toggle("Started On", isOn: binding.hasStart)
                    if draft.hasStart {
                        DatePicker("First Day", selection: binding.startedOn, displayedComponents: .date)
                    }
                    Toggle("Has Ended", isOn: binding.hasEnd)
                    if draft.hasEnd {
                        DatePicker("Last Day", selection: binding.endedOn, displayedComponents: .date)
                    }
                    TextField("Notes", text: binding.notes, prompt: Text("Optional"), axis: .vertical)
                        .lineLimit(1...4)
                }
            } footer: {
                Text("With a start date and no sick pay insurer, Keystone shows the law’s minimum pay when ill (Bern scale). A guide, not advice.")
            }
            Section {
                FormButtons(isNew: draft.editing == nil,
                            delete: { if let job = model.job(draft.editing) { model.delete(job) } },
                            cancel: { model.jobForm = nil },
                            save: { model.saveJobForm() })
            }
        }
        .formStyle(.grouped)
        .onChange(of: draft.editing, initial: true) { if draft.employer.isEmpty { employerFocused = true } }
    }
}

/// Add Sick Days / Edit Sick Days, in the inspector (S-036): for earlier time off, or to fix one.
struct SickLeaveForm: View {
    @Environment(AppModel.self) private var model
    @Query(sort: \Member.createdAt) private var members: [Member]

    var body: some View {
        if let draft = model.sickLeaveForm {
            form(draft)
        }
    }

    private func form(_ draft: SickLeaveDraft) -> some View {
        let binding = Binding { model.sickLeaveForm ?? draft } set: { model.sickLeaveForm = $0 }
        return Form {
            Section {
                Picker("Member", selection: binding.member) {
                    ForEach(members) { Text($0.name).tag(PersistentIdentifier?.some($0.persistentModelID)) }
                }
                DatePicker("First Day Off", selection: binding.from, displayedComponents: .date)
                Toggle("Back at Work", isOn: binding.hasTo)
                if draft.hasTo {
                    DatePicker("Last Day Off", selection: binding.to, displayedComponents: .date)
                }
                FormError(text: draft.datesError, shown: draft.showErrors)
            } header: {
                Text(draft.editing == nil ? "Add Sick Days" : "Edit Sick Days")
            } footer: {
                if !draft.hasTo { Text("Leave it off while still off; “Back at Work” on Household ends it.") }
            }
            Section {
                Toggle("It Was an Accident", isOn: binding.isAccident)
                TextField("Reason", text: binding.reason, prompt: Text("Optional"))
                Toggle("Work Was Told", isOn: binding.informed)
                Toggle("Doctor’s Certificate Handed In", isOn: binding.certificateSent)
                TextField("Notes", text: binding.notes, prompt: Text("Optional"), axis: .vertical)
                    .lineLimit(1...4)
            }
            Section {
                FormButtons(isNew: draft.editing == nil,
                            delete: { if let leave = model.sickLeave(draft.editing) { model.delete(leave) } },
                            cancel: { model.sickLeaveForm = nil },
                            save: { model.saveSickLeaveForm() })
            }
        }
        .formStyle(.grouped)
    }
}
