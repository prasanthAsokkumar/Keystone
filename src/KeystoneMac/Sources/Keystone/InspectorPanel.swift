import AppKit

/// The main window's side panel as AppKit has it. SwiftUI's inspector can miss a "show" that comes while the panel
/// is still closing from the form before, leaving the panel shut around an open form; this reads and fixes that.
@MainActor
enum InspectorPanel {
    private static var items: [NSSplitViewItem] {
        func splitViews(_ view: NSView) -> [NSSplitView] { ((view as? NSSplitView).map { [$0] } ?? []) + view.subviews.flatMap(splitViews) }
        let views = NSApp.windows.filter { $0.canBecomeMain }.compactMap(\.contentView).flatMap(splitViews)
        return views.compactMap { $0.delegate as? NSSplitViewController }.flatMap(\.splitViewItems).filter { $0.behavior == .inspector }
    }

    /// Whether the panel is expanded on screen, whatever the model says.
    static var isShown: Bool { items.contains { !$0.isCollapsed } }

    /// Expands the panel. SwiftUI's binding already says shown, so the two agree again.
    static func show() {
        for item in items where item.isCollapsed { item.animator().isCollapsed = false }
    }
}
