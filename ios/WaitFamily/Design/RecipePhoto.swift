import ImageIO
import SwiftUI
import UIKit

/// A recipe's photo, or its first letter on a warm tile when there is no photo or it won't load.
struct RecipePhoto: View {
    let recipe: Recipe
    var letterSize: CGFloat = 48
    /// Longest side to decode, in pixels, so full-size photos don't fill up memory.
    var maxPixels = 700

    @Environment(SavedRecipes.self) private var saved
    @State private var image: UIImage?

    var body: some View {
        Color.linen
            .overlay {
                if let image {
                    // Cropping hides the overflow but it would still catch taps meant for nearby buttons.
                    Image(uiImage: image).resizable().scaledToFill().allowsHitTesting(false)
                } else {
                    RadialGradient(
                        colors: [.accentGlow, .linen], center: UnitPoint(x: 0.3, y: 0.2), startRadius: 0, endRadius: 260
                    )
                    .overlay {
                        Text(recipe.initial)
                            .font(Font(Typeface.display.font(size: letterSize, weight: 600)))
                            .foregroundStyle(Color.accent)
                    }
                }
            }
            .clipped()
            .accessibilityHidden(true)
            .task(id: recipe.imageURL) {
                image = nil
                guard let url = saved.photoFile(for: recipe) ?? recipe.imageURL else { return }
                image = await PhotoLoader.image(at: url, maxPixels: maxPixels)
            }
    }
}

enum PhotoLoader {
    /// The photo's original file, or nil when it can't be reached or isn't an image.
    @concurrent
    static func data(at url: URL) async -> Data? {
        let request = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 30)
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              // Saved photos and photos stored inside the recipe as data: links have no HTTP status.
              url.isFileURL || url.scheme == "data" || (response as? HTTPURLResponse)?.statusCode == 200,
              let source = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(source) > 0
        else { return nil }
        return data
    }

    @concurrent
    static func image(at url: URL, maxPixels: Int) async -> UIImage? {
        guard let data = await data(at: url),
              let source = CGImageSourceCreateWithData(data as CFData, nil)
        else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary).map(UIImage.init(cgImage:))
    }
}
