import SwiftData
import SwiftUI

/// The person view menu at the bottom of the sidebar (S-037): "Everyone" or one member.
struct PersonPicker: View {
    @Environment(AppModel.self) private var model
    @Query(sort: \Member.createdAt) private var members: [Member]

    var body: some View {
        if members.count > 1 {
            Picker("Show", selection: Binding { model.personView } set: { model.personView = $0 }) {
                Label("Everyone", systemImage: "person.2").tag(PersistentIdentifier?.none)
                Divider()
                ForEach(members) { member in
                    Label(member.name, systemImage: "person").tag(PersistentIdentifier?.some(member.persistentModelID))
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .help("Show one person’s things on every page")
            .padding(.horizontal, Space.md)
            .padding(.bottom, Space.md)
        }
    }
}

/// The sidebar's bottom: the person view for an admin, or who is signed in, with Sign Out (S-071).
struct SidebarFooter: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let id = model.memberSession {
            HStack(spacing: Space.sm) {
                Label(model.member(id)?.name ?? "", systemImage: "person.crop.circle").lineLimit(1)
                Spacer()
                SignInPhoneButton()
                Button("Sign Out", systemImage: "rectangle.portrait.and.arrow.right") { model.lock() }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help("Sign out, so someone else can sign in (Command-L)")
            }
            .padding(.horizontal, Space.lg)
            .padding(.bottom, Space.md)
        } else {
            HStack(spacing: Space.sm) {
                PersonPicker()
                Spacer(minLength: 0)
                SignInPhoneButton().padding(.bottom, Space.md)
            }
            .padding(.trailing, Space.lg)
        }
    }
}

/// Shows the QR code a phone signs in with.
private struct SignInPhoneButton: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Button("Sign In on a Phone", systemImage: "qrcode") { model.signInOnPhone(in: .window) }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .help("Show the QR code to sign in on a phone (⇧⌘L)")
    }
}

/// The bar under the toolbar while the person view is on, so a short list never looks like missing data.
struct PersonViewBar: View {
    @Environment(AppModel.self) private var model
    let person: Member

    var body: some View {
        HStack(spacing: Space.sm) {
            Label("Showing \(person.name)’s things. Shared ones are hidden.", systemImage: "person.crop.circle")
                .foregroundStyle(.secondary)
            Spacer()
            Button("Show Everyone") { model.show(person: nil) }
                .controlSize(.small)
                .help("Show everyone’s and shared things again (⌥⌘0)")
        }
        .font(.callout)
        .padding(.horizontal, Space.margin)
        .padding(.vertical, Space.sm)
        .background(.bar)
        .overlay(alignment: .bottom) { Divider() }
    }
}
