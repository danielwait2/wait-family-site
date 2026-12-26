import SwiftUI
import UIKit

/// Turns hands-free cooking on, then shows that it's listening and what to say.
struct HandsFreeBar: View {
    let handsFree: HandsFree
    let reply: String?
    /// Whether the step on screen has a time to start a timer for.
    let hasTimer: Bool

    @Environment(\.openURL) private var openURL

    var body: some View {
        Group {
            if handsFree.status == .off {
                Button("Go hands-free", systemImage: "mic") { handsFree.turnOn() }
                    .buttonStyle(ChipStyle())
                    .accessibilityHint("Listens for words like next and back")
            } else {
                HStack(spacing: 12) {
                    Image(systemName: isListening ? "mic.fill" : "mic.slash")
                        .foregroundStyle(isListening ? Color.sage : .inkSoft)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(title).textStyle(.label).foregroundStyle(Color.ink)
                        Text(reply ?? detail)
                            .textStyle(.caption)
                            .foregroundStyle(Color.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("hands-free-detail")
                    }
                    Spacer(minLength: 0)
                    action
                    Button("Stop listening", systemImage: "xmark") { handsFree.turnOff() }
                        .labelStyle(.iconOnly)
                        .foregroundStyle(Color.inkSoft)
                        .frame(width: Metrics.tapTarget, height: Metrics.tapTarget)
                        .contentShape(.rect)
                }
                .padding(.leading, 16)
                .padding(.trailing, 6)
                .padding(.vertical, 8)
                .background(Color.linen, in: .rect(cornerRadius: Metrics.radius))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, Metrics.gutter)
        .padding(.top, 8)
        // Like the timers, this stops growing before it crowds out the recipe.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private var isListening: Bool { handsFree.status == .listening }

    private var title: String {
        switch handsFree.status {
        case .off, .preparing: "Getting ready…"
        case .listening: "Listening"
        case .paused: "Paused"
        case .failed: "Hands-free is off"
        }
    }

    private var detail: String {
        switch handsFree.status {
        case .off, .preparing: "This can take a minute the first time."
        case .listening:
            hasTimer ? "Say “next”, “back” or “start timer”." : "Say “next”, “back”, “step 3” or “ingredients”."
        case .paused: "Something else is using the microphone."
        case .failed(.notAllowed): "Turn on the microphone for Wait Family in Settings."
        case .failed(.needsDownload): "Connect to the internet once so your iPhone can download speech recognition."
        case .failed: "Your iPhone can’t listen for commands right now."
        }
    }

    @ViewBuilder private var action: some View {
        if case .failed(let problem) = handsFree.status {
            Button(problem == .notAllowed ? "Settings" : "Try again") {
                if problem != .notAllowed {
                    handsFree.turnOn()
                } else if let url = URL(string: UIApplication.openSettingsURLString) {
                    openURL(url)
                }
            }
            .textStyle(.label)
            .foregroundStyle(Color.accentInk)
            .frame(minHeight: Metrics.tapTarget)
        }
    }
}
