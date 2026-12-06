import CoreGraphics
import SwiftUI

extension View {
    /// A dashboard card: padding, the card surface and its corners. Content of a page, never glass.
    func card(padding: CGFloat = Space.lg) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Surfaces.card, in: RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
    }

    /// A fill under the pointer for custom rows and tiles. Never moves anything, never lowers contrast.
    func hoverFill(cornerRadius: CGFloat = Radius.row) -> some View {
        modifier(HoverFill(cornerRadius: cornerRadius))
    }
}

private struct HoverFill: ViewModifier {
    let cornerRadius: CGFloat
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .background(hovering ? Surfaces.cardHover : .clear,
                        in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .onHover { inside in
                withAnimation(Motion.animation(Motion.hover, reduceMotion: reduceMotion)) { hovering = inside }
            }
    }
}

/// The note under every Swiss rule shown in the UI: what the rule is, and that it's a guide, not advice.
struct GuideNote: View {
    let text: LocalizedStringKey

    init(_ text: LocalizedStringKey) {
        self.text = text
    }

    var body: some View {
        Label(text, systemImage: "info.circle")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .labelStyle(.titleAndIcon)
    }
}

/// A short label in a capsule: a member's name, "Recurring", "Shared".
struct Chip: View {
    let text: String
    var tint: Color? = nil

    var body: some View {
        Text(text)
            .font(.caption)
            .padding(.horizontal, Space.sm)
            .padding(.vertical, Space.xs)
            .foregroundStyle(tint ?? .secondary)
            .background((tint ?? .secondary).opacity(0.12), in: Capsule())
    }
}

/// One money tile: a label, a headline figure, and a few lines under it.
struct Tile<Lines: View>: View {
    let title: LocalizedStringKey
    let value: String
    let negative: Bool
    let action: (() -> Void)?
    @ViewBuilder let lines: Lines

    var body: some View {
        let content = VStack(alignment: .leading, spacing: Space.sm) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.title2.weight(.semibold).monospacedDigit())
                .foregroundStyle(negative ? Tone.negative : .primary)
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            VStack(alignment: .leading, spacing: Space.xs) { lines }
                .font(.callout.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: Layout.tileMinHeight, alignment: .topLeading)
        .card()
        .accessibilityElement(children: .combine)

        if let action {
            Button(action: action) { content.contentShape(.rect) }
                .buttonStyle(.plain)
                .hoverFill(cornerRadius: Radius.md)
        } else {
            content
        }
    }
}

/// A titled dashboard card: a headline, an optional trailing control, and its content.
struct DashboardCard<Trailing: View, Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let trailing: Trailing
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Space.md) {
            // On Overview and Insurance the title folds and moves the card (S-063); elsewhere it is a plain title.
            SectionTitle(title) { trailing }
            Group { content }.unlessFolded()
        }
        .card()
    }
}

extension DashboardCard where Trailing == EmptyView {
    init(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) {
        self.title = title
        trailing = EmptyView()
        self.content = content()
    }
}

extension DashboardCard {
    init(_ title: LocalizedStringKey, @ViewBuilder trailing: () -> Trailing, @ViewBuilder content: () -> Content) {
        self.title = title
        self.trailing = trailing()
        self.content = content()
    }
}

/// The adaptive tile grid of dashboards: four across at the smallest window.
struct TileGrid<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: Layout.tileMinWidth), spacing: Space.md, alignment: .top)],
                  alignment: .leading, spacing: Space.md) {
            content
        }
    }
}

/// A dashboard page's scroll view. Snapshots without Screen Recording permission draw the view hierarchy, which
/// leaves scroll views blank; there the page is laid out flat from the top instead, so it can still be reviewed.
struct PageScroll<Content: View>: View {
    @ViewBuilder let content: Content

    static var flat: Bool {
        ProcessInfo.processInfo.environment["APP_SNAPSHOT"] != nil && !CGPreflightScreenCaptureAccess()
    }

    static var snapshotScroll: CGFloat {
        CGFloat(Double(ProcessInfo.processInfo.environment["APP_SNAPSHOT_SCROLL"] ?? "") ?? .zero)
    }

    var body: some View {
        if Self.flat {
            // Its own height, cut at the window's bottom: a page taller than the window would otherwise draw blank.
            Color.clear
                .overlay(alignment: .top) {
                    VStack(spacing: 0) { content }
                        .fixedSize(horizontal: false, vertical: true)
                        // APP_SNAPSHOT_SCROLL=<points> shows a lower part of a tall page.
                        .offset(y: -Self.snapshotScroll) // grid: ok, snapshots only
                }
            .clipped()
        } else {
            ScrollView { content }
        }
    }
}
