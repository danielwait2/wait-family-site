import Foundation
import Observation

/// Recipes kept on the phone, with their photos, so they open without a connection.
@MainActor
@Observable
final class SavedRecipes {
    private struct Entry: Codable {
        var recipe: Recipe
        let savedAt: Date
        /// Where the photo on disk came from, so a replaced photo is downloaded again.
        var photoSource: URL?
    }

    private var entries: [Int: Entry] = [:]
    private let folder: URL
    private let downloadPhoto: @Sendable (URL) async -> Data?
    @ObservationIgnored private var downloading: Set<Int> = []

    /// `downloadPhoto` returns nil when the photo can't be reached or isn't an image.
    init(folder: URL, downloadPhoto: @escaping @Sendable (URL) async -> Data?) {
        self.folder = folder
        self.downloadPhoto = downloadPhoto
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.pathExtension == "json" {
            guard let data = try? Data(contentsOf: file),
                  let entry = try? JSONDecoder().decode(Entry.self, from: data)
            else { continue }
            entries[entry.recipe.id] = entry
        }
    }

    /// Newest first.
    var recipes: [Recipe] {
        entries.values.sorted { ($0.savedAt, $0.recipe.id) > ($1.savedAt, $1.recipe.id) }.map(\.recipe)
    }

    func contains(_ recipe: Recipe) -> Bool { entries[recipe.id] != nil }

    /// The recipe's photo on disk, if it has been downloaded.
    func photoFile(for recipe: Recipe) -> URL? {
        guard let source = entries[recipe.id]?.photoSource, source == recipe.imageURL else { return nil }
        return photoFile(recipe.id)
    }

    /// Keeps the recipe straight away. Call `downloadMissingPhotos` afterwards for its photo.
    func save(_ recipe: Recipe) throws {
        try write(Entry(recipe: recipe, savedAt: Date(), photoSource: nil))
    }

    /// Keeps a recipe that exists only on this phone, replacing `existing` when it is an edit.
    @discardableResult
    func keep(_ draft: RecipeDraft, replacing existing: Recipe? = nil) throws -> Recipe {
        if let existing, let entry = entries[existing.id] {
            let recipe = draft.recipe(id: existing.id)
            try write(Entry(recipe: recipe, savedAt: entry.savedAt, photoSource: nil))
            return recipe
        }
        // Based on the time so a deleted recipe's id, and its checkmarks, aren't reused.
        var id = -Int(Date().timeIntervalSince1970 * 1000)
        while entries[id] != nil { id -= 1 }
        let recipe = draft.recipe(id: id)
        try write(Entry(recipe: recipe, savedAt: Date(), photoSource: nil))
        return recipe
    }

    /// Moves in the recipes kept from the share sheet. One that can't be saved stays in the inbox for next time.
    func collect(from inbox: SharedInbox) {
        for recipe in inbox.recipes() {
            guard (try? save(recipe)) != nil else { continue }
            inbox.remove(recipe)
        }
    }

    func recipe(id: Int) -> Recipe? { entries[id]?.recipe }

    func remove(_ recipe: Recipe) throws {
        try FileManager.default.removeItem(at: recipeFile(recipe.id))
        entries[recipe.id] = nil
        try? FileManager.default.removeItem(at: photoFile(recipe.id))
    }

    /// Picks up edits made on the site. A recipe that was taken down there stays saved here.
    func update(from latest: [Recipe]) {
        for recipe in latest {
            guard var entry = entries[recipe.id], entry.recipe != recipe else { continue }
            entry.recipe = recipe
            try? write(entry)
        }
    }

    func downloadMissingPhotos() async {
        for recipe in recipes {
            // Photos stored inside the recipe as data: links are already on the phone.
            guard let source = recipe.imageURL, source.scheme != "data", photoFile(for: recipe) == nil,
                  downloading.insert(recipe.id).inserted
            else { continue }
            let data = await downloadPhoto(source)
            downloading.remove(recipe.id)
            // The recipe may have been removed or edited while the photo was downloading.
            guard let data, var entry = entries[recipe.id], entry.recipe.imageURL == source else { continue }
            do {
                try data.write(to: photoFile(recipe.id), options: .atomic)
                entry.photoSource = source
                try write(entry)
            } catch {
                continue
            }
        }
    }

    private func write(_ entry: Entry) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(entry).write(to: recipeFile(entry.recipe.id), options: .atomic)
        entries[entry.recipe.id] = entry
    }

    private func recipeFile(_ id: Int) -> URL { folder.appendingPathComponent("\(id).json") }
    private func photoFile(_ id: Int) -> URL { folder.appendingPathComponent("\(id).photo") }
}
