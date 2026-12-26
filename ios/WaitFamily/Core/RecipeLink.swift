import Foundation

enum RecipeLink {
    /// The web address in what someone typed or pasted, such as "Try this! http://example.com/pie" or "example.com/pie".
    static func url(in text: String) -> URL? {
        let text = text.trimmed
        let link: String
        if let found = text.firstMatch(of: /(?i)https?:\/\/\S+/) {
            link = String(found.0)
        } else if !text.contains(where: \.isWhitespace), text.contains(".") {
            link = "https://" + text
        } else {
            return nil
        }
        guard var parts = URLComponents(string: link), parts.host?.contains(".") == true else { return nil }
        parts.scheme = "https" // iOS blocks plain http pages.
        return parts.url
    }
}
