import SwiftUI

/// The paper behind a screen: a red margin line, and optionally punched holes.
public struct NotebookPage: View {
    private let margin: CGFloat
    private let hasHoles: Bool

    public init(margin: CGFloat, hasHoles: Bool = false) {
        self.margin = margin
        self.hasHoles = hasHoles
    }

    public var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Notebook.paper))
            context.fill(Path(CGRect(x: margin, y: 0, width: 1.2, height: size.height)), with: .color(Notebook.margin))
            if hasHoles {
                for y in stride(from: CGFloat(34), to: size.height, by: 130) {
                    let hole = Path(ellipseIn: CGRect(x: margin / 2 - 6, y: y, width: 12, height: 12))
                    context.fill(hole, with: .color(Notebook.rule.opacity(0.55)))
                    context.stroke(hole, with: .color(Notebook.softInk.opacity(0.45)))
                }
            }
        }
        .ignoresSafeArea(edges: [.horizontal, .bottom])
        .accessibilityHidden(true)
    }
}

/// Text in the title font. Its slanted last letter reaches past the text's own
/// width, where SwiftUI cuts it off; the extra space makes room for it.
public struct TitleText: View {
    private let text: String
    private let size: CGFloat

    public init(text: String, size: CGFloat) {
        self.text = text
        self.size = size
    }

    public var body: some View {
        Text(verbatim: text + " ")
            .font(Notebook.title(size))
            .accessibilityLabel(text)
    }
}

/// A handwritten title with a wavy underline as wide as the text.
public struct NotebookTitle: View {
    private let text: String
    private let size: CGFloat

    public init(_ text: String, size: CGFloat = 30) {
        self.text = text
        self.size = size
    }

    public var body: some View {
        TitleText(text: text, size: size)
            .foregroundStyle(Notebook.ink)
            .padding(.bottom, 4)
            .overlay(alignment: .bottom) {
                Squiggle(seed: UInt64(text.utf8.count))
                    .stroke(Notebook.pen, style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
                    .frame(height: 5)
            }
            .accessibilityAddTraits(.isHeader)
    }
}

/// A note on an empty ruled page. It covers the lines behind its text.
public struct NotebookEmptyState: View {
    private let title: String
    private let message: String
    private let margin: CGFloat

    public init(title: String, message: String, margin: CGFloat) {
        self.title = title
        self.message = message
        self.margin = margin
    }

    public var body: some View {
        VStack(spacing: 8) {
            DoodleIcon(kind: .clipboard, size: 72)
                .foregroundStyle(Notebook.pen)
            TitleText(text: title, size: 26)
                .foregroundStyle(Notebook.ink)
            Text(message)
                .font(Notebook.hand(16))
                .foregroundStyle(Notebook.softInk)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 22)
        .padding(.vertical, 18)
        .background { SketchRectangle(seed: 9, cornerRadius: 12).fill(Notebook.paper) }
        .overlay { SketchRectangle(seed: 9, cornerRadius: 12).stroke(Notebook.ink, lineWidth: 1.4) }
        .padding(12)
        .padding(.leading, margin)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            Canvas { context, size in
                for y in stride(from: CGFloat(28), to: size.height, by: 28) {
                    context.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1)), with: .color(Notebook.rule))
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

public struct DoodleButtonStyle: ButtonStyle {
    private let isProminent: Bool

    public init(isProminent: Bool = false) {
        self.isProminent = isProminent
    }

    public func makeBody(configuration: Configuration) -> some View {
        DoodleButton(configuration: configuration, isProminent: isProminent)
    }

    private struct DoodleButton: View {
        let configuration: Configuration
        let isProminent: Bool
        @Environment(\.isEnabled) private var isEnabled

        #if os(iOS)
        // Tall enough for a finger.
        private let fontSize: CGFloat = 19
        private let verticalPadding: CGFloat = 11
        #else
        private let fontSize: CGFloat = 16
        private let verticalPadding: CGFloat = 5
        #endif

        var body: some View {
            let outline = SketchRectangle(seed: 5, cornerRadius: 9)
            configuration.label
                .font(Notebook.hand(fontSize))
                .foregroundStyle(configuration.role == .destructive ? Notebook.redPen : Notebook.ink)
                .padding(.horizontal, 14)
                .padding(.vertical, verticalPadding)
                .background {
                    outline.fill(isProminent != configuration.isPressed ? Notebook.marker : Notebook.paper)
                }
                .overlay {
                    outline.stroke(configuration.role == .destructive ? Notebook.redPen : Notebook.ink, lineWidth: 1.4)
                }
                .contentShape(Rectangle())
                .opacity(isEnabled ? 1 : 0.45)
        }
    }
}
