import SwiftUI

/// Fixed sizes that aren't spacing. Spacing is `Space` in Grid.swift.
enum Layout {
    /// The Settings window: wide enough for all six tabs in German, the longer language (S-055).
    static let settingsWidth: CGFloat = 700

    /// The main window's minimum: sidebar + a page that still shows a table + the inspector.
    static let windowMinWidth: CGFloat = 1120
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
    /// A dashboard tile's minimum width in an adaptive grid (four across beside the sidebar at the smallest window).
    static let tileMinWidth: CGFloat = 192
    /// A money tile's minimum height, so the four tiles line up when their lines differ.
    static let tileMinHeight: CGFloat = 132
    /// The search field in a filter row.
    static let filterSearchWidth: CGFloat = 220
    /// The leading symbol of a custom row (policies, contracts).
    static let rowIconWidth: CGFloat = 20
    /// A day of "This Week" on the Overview (S-038).
    static let dayTileHeight: CGFloat = 108
    /// The colored dot in front of a week item.
    static let dotSize: CGFloat = 6
    /// The day-and-month badge in front of an appointment.
    static let dateBadgeSize: CGFloat = 44
    /// The notes list beside the open note.
    static let noteListWidth: CGFloat = 300
    /// The "Cancel by" column of policy and contract rows, so dates line up.
    static let deadlineColumnWidth: CGFloat = 180
    /// A date at the start of a row, like "30 Nov 2027".
    static let dateColumnWidth: CGFloat = 112
    /// The year between ‹ and › steppers, so the arrows don't move.
    static let yearLabelWidth: CGFloat = 44
    /// A small progress bar under a figure (health costs, pillar 3a).
    static let progressWidth: CGFloat = 120
    /// An amount typed in a row next to a date (instalment parts).
    static let amountFieldWidth: CGFloat = 96
    /// A popover with one value (Match Bank Balance).
    static let popoverWidth: CGFloat = 320
    /// A list in a popover scrolls beyond this height.
    static let popoverListHeight: CGFloat = 360
    /// A chart inside a dashboard card.
    static let chartHeight: CGFloat = 240
    /// The dot that says which slice a row belongs to.
    static let swatchSize: CGFloat = 10
    /// The narrow right column of a two-column dashboard (Taxes: estimate and papers).
    static let asideWidth: CGFloat = 320
    /// Sheets: one short task (Add Account) and a review list (Import Bank Statement).
    static let sheetWidth: CGFloat = 440
    static let wideSheetWidth: CGFloat = 640
    /// A review list in a sheet scrolls inside this height (Add Documents with many files).
    static let reviewSheetHeight: CGFloat = 520
    static let reviewSheetWidth: CGFloat = 880
    /// The sign-in fields and the sheet for a new code (S-071).
    static let signInWidth: CGFloat = 260
    static let codeSheetWidth: CGFloat = 400
    static let qrCodeSize: CGFloat = 240
    /// The case sheet: its fields beside the letter, an A4 page shown at `letterScale` (S-066).
    static let caseSheetWidth: CGFloat = 920
    static let caseSheetHeight: CGFloat = 720
    static let letterScale: CGFloat = 0.64
    /// A scan's small picture on the Inbox tab, A4 upright (S-068).
    static let paperThumbWidth: CGFloat = 72
    static let paperThumbHeight: CGFloat = 100
    /// The button column of Money Found, so the amounts before it line up.
    static let actionColumnWidth: CGFloat = 176
}
