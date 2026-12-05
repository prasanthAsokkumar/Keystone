import Foundation
import SwiftData
import KeystoneKit

/// M2's checks, one block per story, after M1's.
extension SelfTest {
    static func runM2(_ model: AppModel) async {
        // S-010 Places and tabs
        check("S-010 the sidebar has twelve places", SidebarItem.allCases.count == 12)
        let shortcuts = SidebarItem.allCases.map { "\($0.shortcut.key.character)\($0.shortcut.modifiers.rawValue)" }
        check("S-010 every place has its own Go shortcut", Set(shortcuts).count == shortcuts.count)
        model.show(.assets)
        model.sidebar = .overview
        model.sidebar = .debtsAndAssets
        check("S-010 a place reopens the tab used last", model.tab(of: .debtsAndAssets) == .assets)
        model.stepTab(by: 1)
        check("S-010 Next Tab steps to the next tab", model.tab(of: .debtsAndAssets) == .netWorth)
        model.stepTab(by: 1)
        check("S-010 Next Tab goes round", model.tab(of: .debtsAndAssets) == .debts)
        model.sidebar = .documents
        check("S-010 a place without tabs has nothing to step", !model.hasTabs)
        model.sidebar = .overview
    }
}
