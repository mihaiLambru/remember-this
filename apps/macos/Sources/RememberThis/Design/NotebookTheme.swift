import AppKit
import SwiftUI

/// Colors and fonts of the notebook look. The palette is shared with Android;
/// see packages/design/README.md before changing a value.
enum Notebook {
    static let paper = Color(nsColor: paperNSColor)
    static let rule = color(light: 0xC9DCEB, dark: 0x3A3F47)
    static let margin = color(light: 0xE58B8B, dark: 0x8A4B4B)
    static let ink = color(light: 0x2B3A55, dark: 0xF1EDE0)
    static let softInk = color(light: 0x55617A, dark: 0xB4B2A8)
    static let marker = color(light: 0xFFE27A, dark: 0x4F431A)
    static let pen = color(light: 0x2F5FA8, dark: 0x9CC3FF)
    static let redPen = color(light: 0xB3362B, dark: 0xFF9A8C)

    static var paperNSColor: NSColor { nsColor(light: 0xFBF7EC, dark: 0x24262B) }

    /// The fonts come from the app bundle. Under `swift run` there is no bundle
    /// and SwiftUI falls back to the system font.
    static func title(_ size: CGFloat) -> Font {
        .custom("Caveat-Bold", size: size, relativeTo: .title)
    }

    static func hand(_ size: CGFloat) -> Font {
        .custom("PatrickHand-Regular", size: size, relativeTo: .body)
    }

    private static func color(light: UInt32, dark: UInt32) -> Color {
        Color(nsColor: nsColor(light: light, dark: dark))
    }

    private static func nsColor(light: UInt32, dark: UInt32) -> NSColor {
        NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(
                srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: 1
            )
        }
    }
}
