import Foundation
import Vision

/// Reads printed or handwritten text from photos. This happens on the phone; the photos aren't sent anywhere.
enum PhotoText {
    static func read(_ photos: [Data]) async throws -> String {
        var pages: [String] = []
        for photo in photos {
            var request = RecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            let lines = try await request.perform(on: photo).compactMap { $0.topCandidates(1).first?.string }
            pages.append(lines.joined(separator: "\n"))
        }
        return pages.joined(separator: "\n")
    }
}
