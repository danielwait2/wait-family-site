import SwiftUI

/// A small link that stays out of the way, for reporting, contact and privacy.
struct QuietLink: View {
    let title: String
    let url: URL

    init(_ title: String, to url: URL) {
        self.title = title
        self.url = url
    }

    var body: some View {
        Link(destination: url) {
            Text(title)
                .textStyle(.caption)
                .underline()
                .foregroundStyle(Color.inkFaint)
                .frame(minHeight: Metrics.tapTarget)
                .contentShape(.rect)
        }
    }
}
