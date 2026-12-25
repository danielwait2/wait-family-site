import CoreText
import SwiftUI
import UIKit

/// The site's two typefaces: Fraunces for headings and Source Sans 3 for everything else.
enum Typeface {
    case display, body

    var postScriptName: String {
        switch self {
        case .display: "Fraunces-9ptBlack"
        case .body: "SourceSans3-Roman"
        }
    }

    /// Both are variable fonts, so weight and optical size are set on the font itself.
    func font(size: CGFloat, weight: CGFloat) -> UIFont {
        var axes: [Int: CGFloat] = [Self.axis("wght"): weight]
        if self == .display {
            axes[Self.axis("opsz")] = min(max(size, 9), 144)
            axes[Self.axis("SOFT")] = 0
            axes[Self.axis("WONK")] = 0
        }
        let descriptor = UIFontDescriptor(fontAttributes: [
            .name: postScriptName,
            UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): axes,
        ])
        return UIFont(descriptor: descriptor, size: size)
    }

    private static func axis(_ tag: String) -> Int {
        tag.utf8.reduce(0) { $0 << 8 | Int($1) }
    }
}

struct TextStyle {
    let typeface: Typeface
    let size: CGFloat
    let weight: CGFloat
    let relativeTo: Font.TextStyle

    static let largeTitle = TextStyle(typeface: .display, size: 34, weight: 600, relativeTo: .largeTitle)
    static let title = TextStyle(typeface: .display, size: 24, weight: 600, relativeTo: .title2)
    static let cardTitle = TextStyle(typeface: .display, size: 17, weight: 600, relativeTo: .headline)
    static let cookStep = TextStyle(typeface: .display, size: 28, weight: 500, relativeTo: .title)
    static let cookStepBold = TextStyle(typeface: .display, size: 28, weight: 700, relativeTo: .title)
    static let body = TextStyle(typeface: .body, size: 18, weight: 400, relativeTo: .body)
    static let bodyBold = TextStyle(typeface: .body, size: 18, weight: 700, relativeTo: .body)
    static let label = TextStyle(typeface: .body, size: 16, weight: 600, relativeTo: .callout)
    static let caption = TextStyle(typeface: .body, size: 14, weight: 500, relativeTo: .footnote)
    static let eyebrow = TextStyle(typeface: .body, size: 13, weight: 700, relativeTo: .caption)
}

private struct TextStyleModifier: ViewModifier {
    private let style: TextStyle
    @ScaledMetric private var size: CGFloat

    init(_ style: TextStyle) {
        self.style = style
        _size = ScaledMetric(wrappedValue: style.size, relativeTo: style.relativeTo)
    }

    func body(content: Content) -> some View {
        content.font(Font(style.typeface.font(size: size, weight: style.weight)))
    }
}

extension View {
    /// Applies one of the app's text styles, growing with the reader's text size setting.
    func textStyle(_ style: TextStyle) -> some View {
        modifier(TextStyleModifier(style))
    }

    func eyebrow() -> some View {
        textStyle(.eyebrow).textCase(.uppercase).tracking(1).foregroundStyle(Color.accentInk)
    }
}
