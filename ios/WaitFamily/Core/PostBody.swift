import Foundation

/// A blog post's HTML, read into paragraphs, photos and videos the app can draw itself.
struct PostBody: Equatable, Sendable {
    struct Run: Equatable, Sendable {
        var text: String
        var isBold = false
        var link: URL?
    }

    enum Block: Equatable, Sendable {
        case paragraph([Run])
        case heading(String)
        /// `aspect` is width divided by height, when the post says, so room can be kept while the photo loads.
        case photo(URL, description: String?, aspect: Double?)
        case video(URL)
    }

    let blocks: [Block]

    init(html: String) {
        var reader = PostReader(html: html)
        blocks = reader.read()
    }
}

/// Reads the kind of HTML Blogger writes. Tags it doesn't know are dropped and their text is kept.
private struct PostReader {
    private struct Tag {
        let name: String
        let isClosing: Bool
        let attributes: [String: String]
    }

    private struct Inline {
        let name: String
        let isBold: Bool
        let link: URL?
    }

    private static let blockTags: Set = [
        "p", "div", "h1", "h2", "h3", "h4", "h5", "h6", "ul", "ol", "li", "blockquote", "table", "tr", "td", "th",
        "hr", "figure", "figcaption", "center", "section", "article", "header", "footer", "pre",
    ]
    private static let inlineTags: Set = ["a", "b", "strong", "span", "font", "i", "em", "u"]
    private static let hiddenTags: Set = ["script", "style", "noscript", "xml", "title"]

    private let html: [Unicode.Scalar]
    private var position = 0
    private var blocks: [PostBody.Block] = []
    private var runs: [PostBody.Run] = []
    private var open: [Inline] = []
    private var isHeading = false
    /// The next number for each open list, or nil for a bulleted one.
    private var lists: [Int?] = []

    init(html: String) { self.html = Array(html.unicodeScalars) }

    mutating func read() -> [PostBody.Block] {
        var text = ""
        while position < html.count {
            if html[position] == "<", let next = scalar(at: position + 1), next == "/" || next == "!" || next == "?" || isLetter(next) {
                append(HTMLEntities.decode(text))
                text = ""
                readMarkup()
            } else {
                text.unicodeScalars.append(html[position])
                position += 1
            }
        }
        append(HTMLEntities.decode(text))
        endParagraph()
        return blocks
    }

    // MARK: Tags

    private mutating func readMarkup() {
        if matches("<!--") {
            skip(past: "-->")
            return
        }
        guard let tag = readTag() else { return }
        if !tag.isClosing, Self.hiddenTags.contains(tag.name) {
            skip(past: "</\(tag.name)")
            skip(past: ">")
            return
        }
        handle(tag)
    }

    private mutating func handle(_ tag: Tag) {
        switch tag.name {
        case "br": lineBreak()
        case "img": photo(tag)
        case "iframe", "embed", "video", "source": video(tag.attributes["src"])
        case _ where Self.blockTags.contains(tag.name): block(tag)
        case _ where Self.inlineTags.contains(tag.name): inline(tag)
        default: break
        }
    }

    private mutating func block(_ tag: Tag) {
        endParagraph()
        switch tag.name {
        case "ul", "ol":
            if tag.isClosing { _ = lists.popLast() } else { lists.append(tag.name == "ol" ? 1 : nil) }
        case "li" where !tag.isClosing:
            if let last = lists.indices.last, let number = lists[last] {
                runs = [.init(text: "\(number). ")]
                lists[last] = number + 1
            } else {
                runs = [.init(text: "• ")]
            }
        case "h1", "h2", "h3", "h4", "h5", "h6":
            isHeading = !tag.isClosing
        default: break
        }
    }

    private mutating func inline(_ tag: Tag) {
        if tag.isClosing {
            if let index = open.lastIndex(where: { $0.name == tag.name }) { open.remove(at: index) }
            return
        }
        let style = tag.attributes["style"]?.lowercased().filter { $0 != " " } ?? ""
        let isBold = ["b", "strong"].contains(tag.name) || style.contains("font-weight:bold") || style.contains("font-weight:700")
        let link = tag.name == "a" ? tag.attributes["href"].flatMap { WebLink.url($0) } : nil
        open.append(Inline(name: tag.name, isBold: isBold, link: link))
    }

    private mutating func photo(_ tag: Tag) {
        guard let source = tag.attributes["src"], let url = BlogPhoto.url(source) else { return }
        // Tracking dots, emoji and other tiny pictures aren't photos.
        let sides = [tag.attributes["width"], tag.attributes["height"]].compactMap { $0.flatMap { Int($0) } }
        if let longest = sides.max(), longest <= 48 { return }
        endParagraph()
        let description = tag.attributes["alt"]?.trimmingCharacters(in: .whitespacesAndNewlines)
        blocks.append(.photo(url, description: description?.isEmpty == false ? description : nil, aspect: aspect(tag)))
    }

    /// Newer posts give the photo's size in attributes, and older ones only in its style.
    private func aspect(_ tag: Tag) -> Double? {
        var style: [String: String] = [:]
        for rule in (tag.attributes["style"] ?? "").lowercased().split(separator: ";") {
            let parts = rule.split(separator: ":").map { $0.trimmingCharacters(in: .whitespaces) }
            if parts.count == 2, parts[1].hasSuffix("px") { style[parts[0]] = String(parts[1].dropLast(2)) }
        }
        let sizes = [
            (tag.attributes["data-original-width"], tag.attributes["data-original-height"]),
            (tag.attributes["width"], tag.attributes["height"]),
            (style["width"], style["height"]),
        ]
        for size in sizes {
            if let width = size.0.flatMap(Double.init), let height = size.1.flatMap(Double.init), width > 0, height > 0 {
                return width / height
            }
        }
        return nil
    }

    private mutating func video(_ source: String?) {
        guard let source, let url = BlogVideo.url(source) else { return }
        endParagraph()
        // Older posts name the same video twice, once for each kind of browser.
        if blocks.last != .video(url) { blocks.append(.video(url)) }
    }

    // MARK: Text

    /// Runs of spaces and line endings in HTML count as one space.
    private mutating func append(_ text: String) {
        var collapsed = ""
        var endsWithSpace = runs.last.map { $0.text.last?.isWhitespace ?? false } ?? true
        for character in text {
            if character.isWhitespace {
                if !endsWithSpace { collapsed.append(" ") }
                endsWithSpace = true
            } else {
                collapsed.append(character)
                endsWithSpace = false
            }
        }
        guard !collapsed.isEmpty else { return }
        let isBold = open.contains(where: \.isBold)
        let link = open.last { $0.link != nil }?.link
        if let last = runs.indices.last, runs[last].isBold == isBold, runs[last].link == link {
            runs[last].text += collapsed
        } else {
            runs.append(.init(text: collapsed, isBold: isBold, link: link))
        }
    }

    /// One break starts a new line, and two start a new paragraph.
    private mutating func lineBreak() {
        trimEnd { $0 == " " }
        guard let last = runs.indices.last else { return }
        if runs[last].text.hasSuffix("\n") { endParagraph() } else { runs[last].text += "\n" }
    }

    private mutating func endParagraph() {
        trimEnd(where: \.isWhitespace)
        defer { runs = [] }
        let text = runs.map(\.text).joined()
        guard text.contains(where: { $0.isLetter || $0.isNumber || $0.isPunctuation || $0.isSymbol }), text != "•" else { return }
        blocks.append(isHeading ? .heading(text) : .paragraph(runs))
    }

    private mutating func trimEnd(where isTrimmed: (Character) -> Bool) {
        while let last = runs.indices.last {
            while let character = runs[last].text.last, isTrimmed(character) { runs[last].text.removeLast() }
            if !runs[last].text.isEmpty { return }
            runs.removeLast()
        }
    }

    // MARK: Scanning

    private func scalar(at index: Int) -> Unicode.Scalar? { index < html.count ? html[index] : nil }
    private func isLetter(_ scalar: Unicode.Scalar) -> Bool { scalar.isASCII && scalar.properties.isAlphabetic }
    private func isSpace(_ scalar: Unicode.Scalar) -> Bool { scalar.properties.isWhitespace }

    private func matches(_ text: String, at start: Int? = nil) -> Bool {
        var index = start ?? position
        for wanted in text.unicodeScalars {
            guard let found = scalar(at: index), found.properties.lowercaseMapping == wanted.properties.lowercaseMapping else { return false }
            index += 1
        }
        return true
    }

    /// Moves past the next match, or to the end when there is none.
    private mutating func skip(past text: String) {
        while position < html.count, !matches(text) { position += 1 }
        position = min(position + text.unicodeScalars.count, html.count)
    }

    /// Reads up to a space, a tag's end, or any of the given characters.
    private mutating func word(endingAt ends: Set<Unicode.Scalar>) -> String {
        var word = ""
        while let next = scalar(at: position), !isSpace(next), !ends.contains(next) {
            word.unicodeScalars.append(next)
            position += 1
        }
        return word
    }

    /// Reads a whole tag. Returns nil for declarations such as <!DOCTYPE>.
    private mutating func readTag() -> Tag? {
        position += 1
        let isClosing = scalar(at: position) == "/"
        if isClosing { position += 1 }
        let name = word(endingAt: ["/", ">"]).lowercased()
        var attributes: [String: String] = [:]
        while let next = scalar(at: position), next != ">" {
            if isSpace(next) || next == "/" || next == "=" {
                position += 1
                continue
            }
            let key = word(endingAt: ["=", ">", "/"]).lowercased()
            while let space = scalar(at: position), isSpace(space) { position += 1 }
            guard scalar(at: position) == "=" else { continue }
            position += 1
            while let space = scalar(at: position), isSpace(space) { position += 1 }
            let value: String
            if let quote = scalar(at: position), quote == "\"" || quote == "'" {
                position += 1
                let start = position
                while let character = scalar(at: position), character != quote { position += 1 }
                value = String(String.UnicodeScalarView(html[start..<position]))
                position += 1
            } else {
                value = word(endingAt: [">"])
            }
            if attributes[key] == nil { attributes[key] = HTMLEntities.decode(value) }
        }
        position += 1
        return name.first?.isLetter == true ? Tag(name: name, isClosing: isClosing, attributes: attributes) : nil
    }
}

enum HTMLEntities {
    private static let named: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ", "hellip": "…", "mdash": "—", "ndash": "–",
        "lsquo": "‘", "rsquo": "’", "ldquo": "“", "rdquo": "”", "bull": "•", "middot": "·", "copy": "©", "reg": "®",
        "trade": "™", "deg": "°", "frac12": "½", "frac14": "¼", "frac34": "¾", "cent": "¢", "times": "×", "hearts": "♥",
        "eacute": "é", "egrave": "è", "aacute": "á", "iacute": "í", "oacute": "ó", "uacute": "ú", "ntilde": "ñ",
        "uuml": "ü", "ouml": "ö", "auml": "ä", "ccedil": "ç", "shy": "", "zwj": "\u{200D}", "zwnj": "",
    ]

    /// Turns codes such as &amp; and &#8217; into the characters they stand for.
    static func decode(_ text: String) -> String {
        guard text.contains("&") else { return text }
        var result = ""
        var rest = text[...]
        while let start = rest.firstIndex(of: "&") {
            result += rest[..<start]
            rest = rest[start...]
            if let end = rest.prefix(12).firstIndex(of: ";"),
               let decoded = character(for: rest[rest.index(after: start)..<end]) {
                result += decoded
                rest = rest[rest.index(after: end)...]
            } else {
                result += "&"
                rest = rest.dropFirst()
            }
        }
        return result + rest
    }

    private static func character(for code: Substring) -> String? {
        guard code.first == "#" else { return named[String(code)] ?? named[code.lowercased()] }
        let digits = code.dropFirst()
        let number = digits.first?.lowercased() == "x" ? UInt32(digits.dropFirst(), radix: 16) : UInt32(digits)
        return number.flatMap(Unicode.Scalar.init).map { String(Character($0)) }
    }
}

enum BlogPhoto {
    /// The photo's address, or nil when it's a spacer. Blogger photos are asked for at a width that stays
    /// sharp on a phone, the same as server/src/app.js does for thumbnails.
    static func url(_ source: String) -> URL? {
        guard let url = WebLink.secureURL(source.hasPrefix("//") ? "https:" + source : source), let host = url.host() else { return nil }
        if url.path().hasSuffix("/img/transparent.gif") { return nil }
        guard host.hasSuffix("googleusercontent.com") || host.hasSuffix("bp.blogspot.com") else { return url }
        let size = "(?:s\\d+|w\\d+(?:-h\\d+)?)(?:-[a-z0-9-]+)?"
        let sharp = url.absoluteString
            .replacingOccurrences(of: "/\(size)/(?=[^/]+$)", with: "/w1200/", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: "=\(size)$", with: "=w1200", options: [.regularExpression, .caseInsensitive])
        return URL(string: sharp)
    }
}

enum BlogVideo {
    /// A page that plays the video, or nil when the frame isn't a video.
    static func url(_ source: String) -> URL? {
        guard let url = WebLink.secureURL(source.hasPrefix("//") ? "https:" + source : source), let host = url.host()?.lowercased() else { return nil }
        let parts = url.path().split(separator: "/")
        if host.hasSuffix("youtube.com") || host.hasSuffix("youtube-nocookie.com") {
            guard parts.count >= 2, ["embed", "v"].contains(parts[0]) else { return url }
            let id = parts[1].prefix { $0 != "&" }
            return URL(string: "https://www.youtube.com/watch?v=\(id)")
        }
        if host == "player.vimeo.com" {
            return parts.last.flatMap { URL(string: "https://vimeo.com/\($0)") }
        }
        return host.hasSuffix("blogger.com") && url.path().hasPrefix("/video") ? url : nil
    }
}
