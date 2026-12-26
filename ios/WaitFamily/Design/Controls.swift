import SwiftUI

struct ChipStyle: ButtonStyle {
    enum Kind { case plain, selected, accent }

    var kind = Kind.plain

    @Environment(\.dynamicTypeSize) private var textSize

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .textStyle(.label)
            .lineLimit(textSize.isAccessibilitySize ? 2 : 1)
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
            .frame(minHeight: Metrics.tapTarget)
            .foregroundStyle(foreground)
            .background(background, in: .capsule)
            .overlay { Capsule().strokeBorder(border, lineWidth: 1.5) }
            .opacity(configuration.isPressed ? 0.7 : 1)
    }

    private var foreground: Color {
        switch kind {
        case .plain: .inkSoft
        case .selected: .paper
        case .accent: .accentInk
        }
    }

    private var background: Color {
        switch kind {
        case .plain: .paper
        case .selected: .ink
        case .accent: .accentSoft
        }
    }

    private var border: Color { kind == .plain ? .lineStrong : .clear }
}

struct PrimaryButtonStyle: ButtonStyle {
    var fillsWidth = false

    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .textStyle(.bodyBold)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 22)
            .padding(.vertical, 4)
            .frame(maxWidth: fillsWidth ? .infinity : nil, minHeight: 48)
            .foregroundStyle(isEnabled ? .white : Color.inkFaint)
            .background(background(isPressed: configuration.isPressed), in: .rect(cornerRadius: Metrics.radius))
    }

    private func background(isPressed: Bool) -> Color {
        if !isEnabled { return .line }
        return isPressed ? .accentInk : .accent
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    var fillsWidth = true

    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .textStyle(.bodyBold)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 22)
            .padding(.vertical, 4)
            .frame(maxWidth: fillsWidth ? .infinity : nil, minHeight: 48)
            .foregroundStyle(Color.ink)
            .background(configuration.isPressed ? Color.linen : Color.paper, in: .rect(cornerRadius: Metrics.radius))
            .overlay { RoundedRectangle(cornerRadius: Metrics.radius).strokeBorder(Color.lineStrong, lineWidth: 1.5) }
            .opacity(isEnabled ? 1 : 0.45)
    }
}

struct CheckBox: View {
    let isChecked: Bool

    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 26

    var body: some View {
        RoundedRectangle(cornerRadius: 7)
            .fill(isChecked ? Color.sage : .paper)
            .strokeBorder(isChecked ? Color.sage : .lineStrong, lineWidth: 1.5)
            .frame(width: size, height: size)
            .overlay {
                if isChecked {
                    Image(systemName: "checkmark").font(.footnote.weight(.bold)).foregroundStyle(.white)
                }
            }
    }
}

/// A row of chips that scrolls sideways past the screen's margins.
struct ChipRow<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) { content }
                .padding(.horizontal, Metrics.gutter)
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal, -Metrics.gutter)
    }
}

struct SearchField: View {
    let prompt: String
    @Binding var text: String
    var onSubmit: () -> Void = {}

    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Color.inkFaint)
                .accessibilityHidden(true)
            TextField(prompt, text: $text, prompt: Text(prompt).foregroundStyle(Color.inkFaint))
                .textStyle(.body)
                .foregroundStyle(Color.ink)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .focused($isFocused)
                .onSubmit(onSubmit)
            if !text.isEmpty {
                Button("Clear search", systemImage: "xmark.circle.fill") { text = "" }
                    .labelStyle(.iconOnly)
                    .foregroundStyle(Color.inkFaint)
                    .frame(minWidth: Metrics.tapTarget, minHeight: Metrics.tapTarget)
                    .padding(.trailing, -12)
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 52)
        .background(Color.paper, in: .rect(cornerRadius: Metrics.radius))
        .overlay { RoundedRectangle(cornerRadius: Metrics.radius).strokeBorder(Color.lineStrong, lineWidth: 1.5) }
        .contentShape(.rect)
        .onTapGesture { isFocused = true }
    }
}

struct LoadErrorView: View {
    let message: String
    let retry: () async -> Void

    var body: some View {
        VStack(spacing: 16) {
            Text(message)
                .textStyle(.body)
                .foregroundStyle(Color.inkSoft)
                .multilineTextAlignment(.center)
            Button("Try again") { Task { await retry() } }
                .buttonStyle(PrimaryButtonStyle())
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
}
