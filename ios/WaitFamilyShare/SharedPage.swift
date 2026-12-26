import Foundation
import UniformTypeIdentifiers

/// Finds the recipe in what another app shared.
@MainActor
enum SharedPage {
    static func draft(from providers: [NSItemProvider]) async throws -> RecipeDraft {
        // Safari sends what RecipePage.js read from the open page. Other apps send only the link.
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.propertyList.identifier) {
            guard let page = await openPage(from: provider) else { continue }
            guard let draft = WebRecipe.draft(from: page.blocks, page: page.url) else { throw RecipePageLoader.Failure.noRecipe }
            return draft
        }
        for provider in providers where provider.canLoadObject(ofClass: URL.self) {
            guard let shared = await link(from: provider), let url = RecipeLink.url(in: shared.absoluteString) else { continue }
            return try await RecipePageLoader.draft(at: url)
        }
        throw RecipePageLoader.Failure.unreachable
    }

    // The closures below are @Sendable because the system calls them off the main thread.

    private static func openPage(from provider: NSItemProvider) async -> (url: URL, blocks: [String])? {
        await withCheckedContinuation { continuation in
            provider.loadItem(forTypeIdentifier: UTType.propertyList.identifier, options: nil) { @Sendable item, _ in
                let results = (item as? [String: Any])?[NSExtensionJavaScriptPreprocessingResultsKey] as? [String: Any]
                let url = (results?["url"] as? String).flatMap { URL(string: $0) }
                let blocks = results?["blocks"] as? [String]
                continuation.resume(returning: url.flatMap { url in blocks.map { (url, $0) } })
            }
        }
    }

    private static func link(from provider: NSItemProvider) async -> URL? {
        await withCheckedContinuation { continuation in
            _ = provider.loadObject(ofClass: URL.self) { @Sendable url, _ in continuation.resume(returning: url) }
        }
    }
}
