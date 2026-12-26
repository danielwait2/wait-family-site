import SwiftUI
import UIKit

/// A photo at its own shape, never cropped. It takes up no room when it can't be loaded.
struct StoryPhoto: View {
    let url: URL
    /// Longest side to decode, in pixels, so full-size photos don't fill up memory.
    var maxPixels = 1200
    /// Read aloud by VoiceOver. Leave it out when the photo only decorates its card.
    var description: String?

    /// Width divided by height, if known before the photo loads.
    var expectedAspect: Double?

    private enum Phase {
        case loading, failed
        case loaded(UIImage)
    }

    @State private var phase = Phase.loading

    var body: some View {
        Group {
            switch phase {
            case .loading: Color.linen.aspectRatio(expectedAspect ?? 4 / 3, contentMode: .fit)
            case .failed: Color.clear.frame(height: 0)
            case .loaded(let image):
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel(description ?? "")
            }
        }
        .accessibilityHidden(description == nil)
        .task(id: url) {
            if case .loaded = phase { return }
            let image = await PhotoLoader.image(at: url, maxPixels: maxPixels)
            guard !Task.isCancelled else { return }
            phase = image.map(Phase.loaded) ?? .failed
        }
    }
}
