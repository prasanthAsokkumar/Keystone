import SwiftData
import SwiftUI

/// The main window: sidebar, the current page, the entry form in the inspector, sheets and the undo notice.
struct ContentView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openSettings) private var openSettings
    @Environment(\.undoManager) private var undoManager
    @FocusState private var searchFocused: Bool

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            sidebar
        } detail: {
            page
                .inspector(isPresented: inspectorShown) {
                    inspector
                        .inspectorColumnWidth(min: Layout.inspectorMin, ideal: Layout.inspectorIdeal, max: Layout.inspectorMax)
                }
        }
        .overlay(alignment: .bottom) { NoticeView() }
        .lockable(model)
        // Files dropped anywhere on the window are filed as documents (S-011).
        .dropDestination(for: URL.self) { urls, _ in
            let files = urls.filter(\.isFileURL)
            guard !files.isEmpty, !model.isLocked else { return false }
            model.receive(files: files)
            return true
        }
        .fileImporter(isPresented: $model.pickingDocuments, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { model.receive(files: urls) }
        }
        .sheet(item: model.accountSheet(inSettings: false)) { _ in AccountSheet() }
        .sheet(isPresented: $model.showImport) { ImportSheet() }
        .sheet(item: $model.bulkImport) { _ in BulkImportSheet() }
        .sheet(item: $model.statementReview) { _ in StatementSheet() }
        .onAppear { model.undoManager = undoManager }
        .onChange(of: undoManager) { model.undoManager = undoManager }
        .noInitialFocus()
        .task { model.start(openSettings: openSettings) }
    }

    /// How long after a form opens a "collapsed" report from the panel is taken as left over from the form before.
    static let staleCollapse: TimeInterval = 1

    private var inspectorShown: Binding<Bool> {
        Binding { model.isFormOpen && !model.reopeningPanel } set: { shown in
            if !shown {
                // The panel reports "collapsed" when its closing animation ends. When Keystone is busy, that report can
                // come after the next form opened and would close it at once; people close forms with Cancel, Save or
                // Escape, which don't come this way, so a report that soon after opening is stale. The form stays, and
                // the panel, now collapsed, is opened again: closed for a moment, so SwiftUI sees it change.
                guard Date.now.timeIntervalSince(model.formOpenedAt) > Self.staleCollapse else {
                    model.reopeningPanel = true
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(50))
                        model.reopeningPanel = false
                    }
                    return
                }
                model.closeForms()
            } else if !model.isFormOpen {
                model.newEntry()
            }
        }
    }

    @ViewBuilder
    private var inspector: some View {
        switch model.inspector {
        case .entry, nil: EntryForm()
        case .document: DocumentForm()
        case .insurance: InsuranceForm()
        case .contract: ContractForm()
        case .date: DateForm()
        case .warranty: WarrantyForm()
        case .debt: DebtForm()
        case .asset: AssetForm()
        case .pension: PensionForm()
        case .statement: StatementForm()
        case .goal: GoalForm()
        case .member: MemberForm()
        case .medicine: MedicineForm()
        case .job: EmploymentForm()
        case .sickLeave: SickLeaveForm()
        case .task: TaskForm()
        case .appointment: AppointmentForm()
        }
    }

    private var sidebar: some View {
        @Bindable var model = model
        return List(selection: $model.sidebar) {
            ForEach(SidebarSection.allCases, id: \.self) { section in
                if let title = section.title {
                    Section(String(localized: title)) { rows(section) }
                } else {
                    rows(section)
                }
            }
        }
        .safeAreaInset(edge: .bottom) { PersonPicker() }
        // A second open panel needs its own view: one view keeps only one fileImporter.
        .fileImporter(isPresented: $model.pickingStatement, allowedContentTypes: AppModel.statementTypes) { result in
            if case .success(let url) = result { model.readStatement(url) }
        }
        .navigationSplitViewColumnWidth(min: Layout.sidebarMin, ideal: Layout.sidebarIdeal)
    }

    private func rows(_ section: SidebarSection) -> some View {
        ForEach(section.places) { place in
            SidebarRow(place: place).tag(place)
        }
    }

    @ViewBuilder
    private var page: some View {
        @Bindable var model = model
        let place = model.sidebar ?? .overview
        Group {
            if model.isSearching {
                SearchPage()
            } else {
            switch place {
            case .overview: OverviewPage()
            case .transactions: TransactionsPage()
            case .documents: DocumentsPage()
            case .insurance: InsurancePage()
            case .contracts: ContractsPage()
            case .debtsAndAssets: DebtsAndAssetsPage()
            case .retirement: RetirementPage()
            case .planning: PlanningPage()
            case .taxes: TaxesPage()
            case .household: HouseholdPage()
            case .agenda: AgendaPage()
            case .notes: NotesPage()
            }
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if let person = model.personViewMember { PersonViewBar(person: person) }
        }
        // Search everything (S-046): global across places; Return opens the first result, Escape clears.
        .searchable(text: $model.searchText, placement: .toolbar, prompt: Text("Search Everything"))
        .searchFocused($searchFocused)
        .onSubmit(of: .search) { model.openFirstResult() }
        .onChange(of: model.searchFocus) { searchFocused = true }
        .toolbar {
            if place != .transactions && !model.isSearching {
                ToolbarItem(placement: .principal) { PlaceTabsPicker(place: place) }
            }
        }
    }
}

/// A sidebar place. Insurance, Taxes and Documents take dragged entries and documents (S-058), like a mailbox in Mail.
private struct SidebarRow: View {
    @Environment(AppModel.self) private var model
    let place: SidebarItem
    @State private var targeted = false

    var body: some View {
        let label = Label(place.title, systemImage: place.symbol)
        if place.takesDrops {
            label
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .background(targeted ? Palette.dropTarget : .clear,
                            in: RoundedRectangle(cornerRadius: Radius.xs))
                .dropDestination(for: String.self) { texts, _ in model.drop(texts, on: place) } isTargeted: { targeted = $0 }
        } else {
            label
        }
    }
}

/// The notice at the bottom of the window: what just happened, with Undo for 12 seconds.
struct NoticeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if let notice = model.notice {
                HStack(spacing: Space.md) {
                    Text(notice.text)
                        .lineLimit(1)
                    if let undo = notice.undo {
                        Button("Undo", action: undo)
                            .buttonStyle(.borderless)
                    }
                }
                .padding(.horizontal, Space.lg)
                .padding(.vertical, Space.sm)
                .glassEffect(.regular, in: Capsule())
                .padding(.bottom, Space.xl)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
                .accessibilityElement(children: .contain)
                .task(id: notice.id) {
                    AccessibilityNotification.Announcement(notice.text).post()
                    try? await Task.sleep(for: .seconds(12))
                    if model.notice?.id == notice.id { withMotion(Motion.dismiss) { model.notice = nil } }
                }
            }
        }
        .animation(Motion.animation(Motion.appear, reduceMotion: reduceMotion), value: model.notice?.id)
    }
}
