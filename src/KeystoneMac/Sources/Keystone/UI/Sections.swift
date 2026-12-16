import KeystoneKit
import SwiftUI

/// One card of a page whose cards move and fold (S-063): where it stands among the cards shown now.
struct PageSection: Equatable {
    let page: LayoutPage
    let key: String
    let folded: Bool
    let canMoveUp: Bool
    let canMoveDown: Bool
}

extension EnvironmentValues {
    /// Set by `SectionStack` for each card; a card's title reads it to offer folding and moving.
    @Entry var pageSection: PageSection?
}

/// A page's movable cards, in the user's order. Each card is given by its key; `nil` content leaves it out (a card
/// that has nothing to show today, like Left This Month), and moving skips it.
struct SectionStack: View {
    @Environment(AppModel.self) private var model
    let page: LayoutPage
    let card: (String) -> AnyView?

    var body: some View {
        // Read from the settings each time, so a move or fold redraws the page.
        let layout = model.pageLayout(page)
        let cards = layout.arranged(page.sections).compactMap { key in card(key).map { (key, $0) } }
        let shown = cards.map(\.0)
        ForEach(cards, id: \.0) { key, view in
            // The layout is the admin's, so a member's cards don't fold or move (S-071).
            view.environment(\.pageSection, model.isRestricted ? nil : PageSection(page: page, key: key, folded: layout.folded.contains(key),
                                                        canMoveUp: PageLayout.canMove(key, by: -1, shown: shown),
                                                        canMoveDown: PageLayout.canMove(key, by: 1, shown: shown)))
        }
        .environment(\.shownSections, shown)
    }
}

extension EnvironmentValues {
    @Entry var shownSections: [String] = []
}

/// A card's title. In a `SectionStack` it gets a fold chevron and, in its menu and context menu, Move Up and Move Down.
struct SectionTitle<Trailing: View>: View {
    @Environment(AppModel.self) private var model
    @Environment(\.pageSection) private var section
    @Environment(\.shownSections) private var shown
    let title: LocalizedStringKey
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.xs) {
            if let section {
                Button {
                    model.toggleFold(section.key, on: section.page)
                } label: {
                    Label(section.folded ? "Unfold" : "Fold", systemImage: "chevron.right")
                        .labelStyle(.iconOnly)
                        .rotationEffect(.degrees(section.folded ? 0 : 90))
                        .frame(width: Layout.rowIconWidth / 2)
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .help(section.folded ? "Show this card’s content" : "Fold this card to its title")
            }
            Text(title).font(.headline)
            Spacer()
            if section?.folded != true { trailing }
            if let section {
                Menu {
                    menuItems(section)
                } label: {
                    Label("Card", systemImage: "ellipsis")
                        .labelStyle(.iconOnly)
                }
                .menuStyle(.button)
                .menuIndicator(.hidden)
                .buttonStyle(.borderless)
                .fixedSize()
                .foregroundStyle(.secondary)
                .help("Move or fold this card")
            }
        }
        .contentShape(.rect)
        .contextMenu { if let section { menuItems(section) } }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private func menuItems(_ section: PageSection) -> some View {
        Button("Move Up") { model.moveSection(section.key, by: -1, on: section.page, shown: shown) }
            .disabled(!section.canMoveUp)
        Button("Move Down") { model.moveSection(section.key, by: 1, on: section.page, shown: shown) }
            .disabled(!section.canMoveDown)
        Divider()
        Button(section.folded ? "Unfold" : "Fold") { model.toggleFold(section.key, on: section.page) }
    }
}

extension SectionTitle {
    init(_ title: LocalizedStringKey, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.trailing = trailing()
    }
}

extension SectionTitle where Trailing == EmptyView {
    init(_ title: LocalizedStringKey) {
        self.title = title
        trailing = EmptyView()
    }
}

extension View {
    /// Leaves out a folded card's content.
    func unlessFolded() -> some View { modifier(UnlessFolded()) }
}

private struct UnlessFolded: ViewModifier {
    @Environment(\.pageSection) private var section

    func body(content: Content) -> some View {
        if section?.folded != true { content }
    }
}
