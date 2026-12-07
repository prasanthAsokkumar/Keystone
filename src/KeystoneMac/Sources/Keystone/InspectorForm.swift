import AppKit
import Foundation

/// The one form the inspector shows (architecture review 2026-12-05). One stored value instead of an optional draft
/// per form, so two forms can never be open by accident and a new form that the inspector doesn't show fails to
/// compile (ContentView switches over it).
enum InspectorForm: Equatable {
    case entry(EntryDraft)
    case document(DocumentDraft)
    case insurance(InsuranceDraft)
    case contract(ContractDraft)
    case date(DateDraft)
    case warranty(WarrantyDraft)
    case debt(DebtDraft)
    case asset(AssetDraft)
    case goal(GoalDraft)
    case member(MemberDraft)
    case medicine(MedicineDraft)
    case job(EmploymentDraft)
    case sickLeave(SickLeaveDraft)
    case task(TaskDraft)
    case appointment(AppointmentDraft)
    case pension(PensionDraft)
    /// A statement opens over its account's form, and saving or cancelling returns to it (S-027).
    case statement(StatementDraft, over: PensionDraft?)
}

/// Each form keeps its own optional property, as a view over `inspector`, so forms and actions read and write
/// `model.goalForm` as before. Setting one replaces whatever form was open; setting nil closes only that form.
extension AppModel {
    var entryForm: EntryDraft? {
        get { if case .entry(let draft) = inspector { draft } else { nil } }
        set {
            if let newValue { inspector = .entry(newValue) } else if case .entry = inspector { inspector = nil }
        }
    }

    var documentForm: DocumentDraft? {
        get { if case .document(let draft) = inspector { draft } else { nil } }
        set {
            if let newValue { inspector = .document(newValue) } else if case .document = inspector { inspector = nil }
        }
    }

    var insuranceForm: InsuranceDraft? {
        get { if case .insurance(let draft) = inspector { draft } else { nil } }
        set {
            if let newValue { inspector = .insurance(newValue) } else if case .insurance = inspector { inspector = nil }
        }
    }

    var contractForm: ContractDraft? {
        get { if case .contract(let draft) = inspector { draft } else { nil } }
        set {
            if let newValue { inspector = .contract(newValue) } else if case .contract = inspector { inspector = nil }
        }
    }

    var dateForm: DateDraft? {
        get { if case .date(let draft) = inspector { draft } else { nil } }
        set {
            if let newValue { inspector = .date(newValue) } else if case .date = inspector { inspector = nil }
        }
    }

    var warrantyForm: WarrantyDraft? {
        get { if case .warranty(let draft) = inspector { draft } else { nil } }
        set {
            if let newValue { inspector = .warranty(newValue) } else if case .warranty = inspector { inspector = nil }
        }
    }

    var debtForm: DebtDraft? {
        get { if case .debt(let draft) = inspector { draft } else { nil } }
        set {
            if let newValue { inspector = .debt(newValue) } else if case .debt = inspector { inspector = nil }
        }
    }

    var assetForm: AssetDraft? {
        get { if case .asset(let draft) = inspector { draft } else { nil } }
        set {
            if let newValue { inspector = .asset(newValue) } else if case .asset = inspector { inspector = nil }
        }
    }

    var goalForm: GoalDraft? {
        get { if case .goal(let draft) = inspector { draft } else { nil } }
        set {
            if let newValue { inspector = .goal(newValue) } else if case .goal = inspector { inspector = nil }
        }
    }

    var memberForm: MemberDraft? {
        get { if case .member(let draft) = inspector { draft } else { nil } }
        set {
            if let newValue { inspector = .member(newValue) } else if case .member = inspector { inspector = nil }
        }
    }

    var medicineForm: MedicineDraft? {
        get { if case .medicine(let draft) = inspector { draft } else { nil } }
        set {
            if let newValue { inspector = .medicine(newValue) } else if case .medicine = inspector { inspector = nil }
        }
    }

    var jobForm: EmploymentDraft? {
        get { if case .job(let draft) = inspector { draft } else { nil } }
        set {
            if let newValue { inspector = .job(newValue) } else if case .job = inspector { inspector = nil }
        }
    }

    var sickLeaveForm: SickLeaveDraft? {
        get { if case .sickLeave(let draft) = inspector { draft } else { nil } }
        set {
            if let newValue { inspector = .sickLeave(newValue) } else if case .sickLeave = inspector { inspector = nil }
        }
    }

    var taskForm: TaskDraft? {
        get { if case .task(let draft) = inspector { draft } else { nil } }
        set {
            if let newValue { inspector = .task(newValue) } else if case .task = inspector { inspector = nil }
        }
    }

    var appointmentForm: AppointmentDraft? {
        get { if case .appointment(let draft) = inspector { draft } else { nil } }
        set {
            if let newValue { inspector = .appointment(newValue) } else if case .appointment = inspector { inspector = nil }
        }
    }

    var pensionForm: PensionDraft? {
        get {
            switch inspector {
            case .pension(let draft): draft
            case .statement(_, let account): account
            default: nil
            }
        }
        set {
            switch (inspector, newValue) {
            case (.statement(let statement, _), let account): inspector = .statement(statement, over: account)
            case (_, let account?): inspector = .pension(account)
            case (.pension, nil): inspector = nil
            default: break
            }
        }
    }

    var statementForm: StatementDraft? {
        get { if case .statement(let draft, _) = inspector { draft } else { nil } }
        set {
            switch (inspector, newValue) {
            case (.statement(_, let account), let statement?): inspector = .statement(statement, over: account)
            case (.pension(let account), let statement?): inspector = .statement(statement, over: account)
            case (_, let statement?): inspector = .statement(statement, over: nil)
            case (.statement(_, let account), nil): inspector = account.map(InspectorForm.pension)
            default: break
            }
        }
    }

    /// The inspector holds one form at a time.
    var isFormOpen: Bool { inspector != nil }

    func closeForms() { inspector = nil }

    /// View ▸ Show/Hide Inspector: closes the open form, or opens a new entry.
    func toggleInspector() {
        if isFormOpen { closeForms() } else { newEntry() }
    }

    /// Once a form's panel has had time to open, makes sure it did: SwiftUI can miss a "show" that comes while the
    /// panel of the form before is still closing.
    func checkPanelShown() {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(700))
            if isFormOpen, !InspectorPanel.isShown { InspectorPanel.show() }
        }
    }

    /// The side panel reports it was shown or collapsed. Every form Keystone closes (Save, Cancel, Escape, Hide
    /// Inspector, a page change) makes the panel report "collapsed" once its closing animation ends, which on a busy
    /// Mac can be well after the next form opened. That report is not a request: the form stays and its panel opens
    /// again. The one collapse that is a request is dragging the panel shut, which happens with the mouse button down.
    func panelReported(shown: Bool) {
        if shown {
            if !isFormOpen { newEntry() }
            return
        }
        guard isFormOpen else { return }
        // At most twice per form: if macOS keeps shutting the panel (a window too narrow for it), the two would
        // take turns forever, so then the collapse stands and the form closes as asked.
        if NSEvent.pressedMouseButtons & 1 == 0, panelReopens < 2 {
            panelReopens += 1
            InspectorPanel.show()
        } else {
            closeForms()
        }
    }
}
