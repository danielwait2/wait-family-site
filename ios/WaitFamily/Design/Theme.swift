import SwiftUI

/// Colors from client/src/index.css.
extension Color {
    static let cream = Color(hex: 0xFBF6EE)
    static let paper = Color(hex: 0xFFFDF8)
    static let linen = Color(hex: 0xF4ECE0)
    static let ink = Color(hex: 0x2B211B)
    static let inkSoft = Color(hex: 0x5A4B41)
    static let inkFaint = Color(hex: 0x76665A)
    static let line = Color(hex: 0xE9DDCD)
    static let lineStrong = Color(hex: 0xD9C8B3)
    static let accent = Color(hex: 0xB04F27)
    static let accentInk = Color(hex: 0x8C3B1A)
    static let accentSoft = Color(hex: 0xF6E2D4)
    static let sage = Color(hex: 0x4F6B4A)
    static let sageSoft = Color(hex: 0xE2EBDC)
    static let accentGlow = Color(hex: 0xFBE9DC)

    private init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double(hex >> 16 & 0xFF) / 255,
            green: Double(hex >> 8 & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

enum Metrics {
    static let gutter: CGFloat = 16
    static let smallRadius: CGFloat = 10
    static let radius: CGFloat = 14
    static let tapTarget: CGFloat = 44
}
