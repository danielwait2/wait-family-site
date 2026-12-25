import SwiftUI

/// Text with some words in the bold accent color. The app's variable fonts ignore the usual bold markup,
/// so each part gets its own font.
struct EmphasizedText: View {
    struct Part {
        let text: String
        var isEmphasized = false
    }

    private let parts: [Part]
    private let style: TextStyle
    private let emphasis: TextStyle
    @ScaledMetric private var size: CGFloat

    init(_ parts: [Part], style: TextStyle = .body, emphasis: TextStyle = .bodyBold) {
        self.parts = parts
        self.style = style
        self.emphasis = emphasis
        _size = ScaledMetric(wrappedValue: style.size, relativeTo: style.relativeTo)
    }

    var body: some View {
        Text(parts.reduce(into: AttributedString()) { result, part in
            var text = AttributedString(part.text)
            let style = part.isEmphasized ? emphasis : style
            text.font = Font(style.typeface.font(size: size, weight: style.weight))
            if part.isEmphasized { text.foregroundColor = .accentInk }
            result += text
        })
    }
}

extension EmphasizedText {
    init(ingredient: IngredientScaler.Line) {
        self.init([Part(text: ingredient.amount ?? "", isEmphasized: true), Part(text: ingredient.rest)])
    }

    /// A step with its cooking times picked out.
    init(step: String, style: TextStyle = .body, emphasis: TextStyle = .bodyBold) {
        self.init(StepTimers.split(step).map { part in
            switch part {
            case .text(let text): Part(text: text)
            case .time(let text, _): Part(text: text, isEmphasized: true)
            }
        }, style: style, emphasis: emphasis)
    }
}
