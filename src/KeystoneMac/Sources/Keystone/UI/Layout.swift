import SwiftUI

/// Fixed sizes that aren't spacing. Spacing is `Space` in Grid.swift.
enum Layout {
    /// The main window's minimum: sidebar + a page that still shows a table + the inspector.
    static let windowMinWidth: CGFloat = 1080
    static let windowMinHeight: CGFloat = 640
    /// Sidebar column.
    static let sidebarMin: CGFloat = 200
    static let sidebarIdeal: CGFloat = 224
    /// The inspector that holds a form (add or edit an entry, a document…).
    static let inspectorMin: CGFloat = 320
    static let inspectorIdeal: CGFloat = 360
    static let inspectorMax: CGFloat = 480
    /// A page's content never gets wider than this; wider windows add margin.
    static let contentMaxWidth: CGFloat = 1200
    /// A dashboard tile's minimum width in an adaptive grid (four across at 1200).
    static let tileMinWidth: CGFloat = 220
    /// Sheets: one short task (Add Account) and a review list (Import Bank Statement).
    static let sheetWidth: CGFloat = 440
    static let wideSheetWidth: CGFloat = 640
}
