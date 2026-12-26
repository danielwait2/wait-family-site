import Foundation

/// Recipes kept from the share sheet, waiting for the app to move them into Saved.
/// The share extension runs outside the app and can't reach Saved itself, so both use a folder they share.
struct SharedInbox: Sendable {
    let folder: URL

    #if canImport(Darwin)
    /// Must match Config/AppGroup.entitlements.
    static let group = "group.com.thewaitfamily.app"

    /// Nil when the app was signed without the app group.
    static var shared: SharedInbox? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
            .map { SharedInbox(folder: $0.appendingPathComponent("Inbox")) }
    }
    #endif

    func add(_ draft: RecipeDraft) throws {
        // Negative like every phone-only recipe, and never reused, so moving one twice can't make a copy.
        var id = -Int(Date().timeIntervalSince1970 * 1000)
        while FileManager.default.fileExists(atPath: file(id).path) { id -= 1 }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(draft.recipe(id: id)).write(to: file(id), options: .atomic)
    }

    /// Oldest first.
    func recipes() -> [Recipe] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }
            .compactMap { try? JSONDecoder().decode(Recipe.self, from: Data(contentsOf: $0)) }
            .sorted { $0.id > $1.id }
    }

    func remove(_ recipe: Recipe) { try? FileManager.default.removeItem(at: file(recipe.id)) }

    private func file(_ id: Int) -> URL { folder.appendingPathComponent("\(id).json") }
}
