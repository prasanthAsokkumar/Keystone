import SwiftUI
import KeystoneKit

/// "Bring In Your Data?" (S-008): reads a copy of the Earlier Keystone's database and imports it on request.
struct ImportSheet: View {
    @Environment(AppModel.self) private var model
    @State private var state: LoadState = .reading

    enum LoadState {
        case reading, found(EarlierKeystone), notFound, failed
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.lg) {
            Label {
                Text("Bring In Your Data?").font(.title2.weight(.semibold))
            } icon: {
                Image(systemName: "square.and.arrow.down.on.square").foregroundStyle(Palette.accentText)
            }
            switch state {
            case .reading:
                ProgressView("Reading Earlier Keystone…").controlSize(.small)
            case .found(let data):
                Text("Keystone found your data from the earlier version. It’s copied, never changed.")
                Text(found(data)).foregroundStyle(.secondary)
                if !model.isEmpty {
                    let missing = model.missingCount(in: data)
                    if missing > 0 {
                        Text(Formats.inflected(AttributedString(localized: "Not in Keystone yet: ^[\(missing) thing](inflect: true), like debts, insurance, documents or notes. Add What’s Missing brings in only those and changes nothing else.")))
                    }
                    Text("Import replaces the accounts, entries and debts already in Keystone.")
                        .foregroundStyle(Tone.warning)
                }
            case .notFound:
                Text("Keystone didn’t find the Earlier Keystone’s data on this Mac.")
            case .failed:
                Text("Unable to read the Earlier Keystone database. Quit the earlier app and try again.")
            }
            HStack {
                Spacer()
                switch state {
                case .found(let data):
                    // Starting empty only means something while Keystone is empty.
                    if model.isEmpty {
                        Button("Start Empty") { model.declineImport() }
                            .keyboardShortcut(.cancelAction)
                    } else {
                        Button("Cancel") { model.showImport = false }.keyboardShortcut(.cancelAction)
                    }
                    // With data in Keystone already, the safe choice is the default one.
                    if !model.isEmpty && model.missingCount(in: data) > 0 {
                        Button("Import") {
                            model.importEarlier(data)
                            model.showImport = false
                        }
                        Button("Add What’s Missing") { model.addMissing(data) }
                            .keyboardShortcut(.defaultAction)
                            .buttonStyle(.borderedProminent)
                    } else {
                        Button("Import") {
                            model.importEarlier(data)
                            model.showImport = false
                        }
                        .keyboardShortcut(.defaultAction)
                        .buttonStyle(.borderedProminent)
                    }
                case .failed:
                    Button("Cancel") { model.showImport = false }.keyboardShortcut(.cancelAction)
                    Button("Try Again") { Task { await read() } }.keyboardShortcut(.defaultAction)
                default:
                    Button("Cancel") { model.showImport = false }.keyboardShortcut(.cancelAction)
                }
            }
        }
        .padding(Space.xl)
        .frame(width: Layout.sheetWidth, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .noInitialFocus()
        .task { await read() }
    }

    private func read() async {
        state = .reading
        do {
            state = .found(try await AppModel.readEarlier())
        } catch EarlierKeystone.Failure.notFound {
            state = .notFound
        } catch {
            state = .failed
        }
    }

    /// "3 members, 3 accounts, 13 entries, 1 debt".
    private func found(_ data: EarlierKeystone) -> String {
        [Formats.inflected(AttributedString(localized: "^[\(data.members.count) member](inflect: true)")),
         Formats.inflected(AttributedString(localized: "^[\(data.accounts.count) account](inflect: true)")),
         Formats.inflected(AttributedString(localized: "^[\(data.entries.count) entry](inflect: true)")),
         Formats.inflected(AttributedString(localized: "^[\(data.debts.count) debt](inflect: true)"))].joined(separator: ", ")
    }
}
