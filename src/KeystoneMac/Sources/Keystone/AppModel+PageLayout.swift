import Foundation
import KeystoneKit

/// Cards that move and fold (S-063): Overview and Insurance keep their order and folds with the household's settings.
extension AppModel {
    func pageLayout(_ page: LayoutPage) -> PageLayout { isRestricted ? PageLayout() : PageLayouts.read(settings.pageLayout, page: page) }

    private func setLayout(_ layout: PageLayout, of page: LayoutPage) {
        guard !isRestricted else { return } // the layout is the admin's
        settings.pageLayout = PageLayouts.write(layout, page: page, into: settings.pageLayout)
        save()
    }

    /// Moves a card up (−1) or down (+1) among the cards the page shows now.
    func moveSection(_ key: String, by offset: Int, on page: LayoutPage, shown: [String]) {
        var layout = pageLayout(page)
        layout.move(key, by: offset, shown: shown, defaults: page.sections)
        setLayout(layout, of: page)
    }

    func toggleFold(_ key: String, on page: LayoutPage) {
        var layout = pageLayout(page)
        layout.toggleFold(key)
        setLayout(layout, of: page)
    }

    /// The page in the sidebar whose cards move, if it is one.
    var currentLayoutPage: LayoutPage? {
        switch sidebar {
        case .overview?: .overview
        case .insurance?: .insurance
        default: nil
        }
    }

    /// Puts the page's cards back in their first order, all unfolded. Undo puts the user's layout back.
    func resetLayout(of page: LayoutPage) {
        let before = pageLayout(page)
        guard !before.isDefault else { return }
        setLayout(PageLayout(), of: page)
        registerUndo(String(localized: "Reset Card Layout"), notice: String(localized: "Cards back in their first order")) { model in
            model.setLayout(before, of: page)
        }
    }
}
