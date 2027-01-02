import SwiftUI

#if canImport(UIKit)
import UIKit
public typealias PlatformColor = UIColor
#else
import AppKit
public typealias PlatformColor = NSColor
#endif

/// Colors and fonts of the notebook look on the Mac and iOS. The palette is
/// shared with Android; see packages/design/README.md before changing a value.
public enum Notebook {
    public static let paper = Color(platformColor: paperPlatformColor)
    public static let rule = color(light: 0xC9DCEB, dark: 0x3A3F47)
    public static let margin = color(light: 0xE58B8B, dark: 0x8A4B4B)
    public static let ink = color(light: 0x2B3A55, dark: 0xF1EDE0)
    public static let softInk = color(light: 0x55617A, dark: 0xB4B2A8)
    public static let marker = color(light: 0xFFE27A, dark: 0x4F431A)
    public static let pen = color(light: 0x2F5FA8, dark: 0x9CC3FF)
    public static let redPen = color(light: 0xB3362B, dark: 0xFF9A8C)

    public static var paperPlatformColor: PlatformColor { platformColor(light: 0xFBF7EC, dark: 0x24262B) }

    /// The fonts come from the app bundle. Under `swift run` there is no bundle
    /// and SwiftUI falls back to the system font.
    public static func title(_ size: CGFloat) -> Font {
        .custom("Caveat-Bold", size: size, relativeTo: .title)
    }

    public static func hand(_ size: CGFloat) -> Font {
        .custom("PatrickHand-Regular", size: size, relativeTo: .body)
    }

    private static func color(light: UInt32, dark: UInt32) -> Color {
        Color(platformColor: platformColor(light: light, dark: dark))
    }

    private static func platformColor(light: UInt32, dark: UInt32) -> PlatformColor {
        #if canImport(UIKit)
        UIColor { PlatformColor(hex: $0.userInterfaceStyle == .dark ? dark : light) }
        #else
        NSColor(name: nil) { PlatformColor(hex: $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light) }
        #endif
    }
}

private extension PlatformColor {
    convenience init(hex: UInt32) {
        let red = CGFloat((hex >> 16) & 0xFF) / 255
        let green = CGFloat((hex >> 8) & 0xFF) / 255
        let blue = CGFloat(hex & 0xFF) / 255
        #if canImport(UIKit)
        self.init(red: red, green: green, blue: blue, alpha: 1)
        #else
        self.init(srgbRed: red, green: green, blue: blue, alpha: 1)
        #endif
    }
}

private extension Color {
    init(platformColor: PlatformColor) {
        #if canImport(UIKit)
        self.init(uiColor: platformColor)
        #else
        self.init(nsColor: platformColor)
        #endif
    }
}
