import Foundation

enum WebLink {
    /// Only web addresses, so nothing on the site can open other kinds of links from the app.
    static func url(_ text: String) -> URL? {
        guard let parts = URLComponents(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = parts.scheme?.lowercased(), ["http", "https"].contains(scheme),
              parts.host?.isEmpty == false
        else { return nil }
        return parts.url
    }

    /// iOS blocks plain http images, so ask for the https version.
    static func secureURL(_ text: String) -> URL? {
        guard let url = url(text), var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        parts.scheme = "https"
        return parts.url
    }
}
