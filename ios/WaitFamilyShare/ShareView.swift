import SwiftUI

/// Shows the recipe found on the shared page, to check before it is kept.
/// Apple gives share extensions no supported way to open their app, so the recipe is kept from here.
struct ShareView: View {
    private enum Phase {
        case loading
        case found(RecipeDraft)
        case kept(RecipeDraft)
        case failed(String)
    }

    let load: () async throws -> RecipeDraft
    let close: () -> Void
    @State private var phase = Phase.loading
    @State private var saveFailed = false

    var body: some View {
        NavigationStack {
            Group {
                switch phase {
                case .loading: loading
                case .found(let draft): review(draft)
                case .kept(let draft): kept(draft)
                case .failed(let reason): failed(reason)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.cream)
            .navigationTitle("Wait Family")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if !isKept {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: close) }
                }
            }
        }
        .tint(.accent)
        .preferredColorScheme(.light)
        .task {
            do {
                phase = .found(try await load())
            } catch {
                phase = .failed(error.localizedDescription)
            }
        }
        .alert("Couldn’t keep the recipe", isPresented: $saveFailed) {
            Button("OK") {}
        } message: {
            Text("Your iPhone may be out of space.")
        }
    }

    private var isKept: Bool {
        if case .kept = phase { true } else { false }
    }

    private var loading: some View {
        VStack(spacing: 14) {
            ProgressView()
            Text("Getting the recipe").textStyle(.bodyBold).foregroundStyle(Color.ink)
        }
    }

    private func review(_ draft: RecipeDraft) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(draft.title)
                        .textStyle(.title)
                        .foregroundStyle(Color.ink)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("shared-recipe-title")
                    Text(details(draft)).textStyle(.caption).foregroundStyle(Color.inkFaint)
                }
                Text("Imports can miss things. Check it over here. You can edit it later in the app.")
                    .textStyle(.label)
                    .foregroundStyle(Color.sage)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(Color.sageSoft, in: .rect(cornerRadius: Metrics.radius))
                lines("Ingredients", draft.ingredientLines)
                lines("Steps", draft.stepLines, isNumbered: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Metrics.gutter)
            .padding(.vertical, 20)
        }
        .safeAreaInset(edge: .bottom) {
            Button("Keep on my phone") { keep(draft) }
                .buttonStyle(PrimaryButtonStyle(fillsWidth: true))
                .padding(Metrics.gutter)
                .background(Color.cream)
        }
    }

    private func kept(_ draft: RecipeDraft) -> some View {
        message {
            Image(systemName: "bookmark.fill").font(.largeTitle).foregroundStyle(Color.sage).accessibilityHidden(true)
            Text("It’s on your phone").textStyle(.title).foregroundStyle(Color.ink)
            Text("“\(draft.title)” is in Saved in the Wait Family app. Edit it there, or send it to the family.")
                .textStyle(.body)
                .foregroundStyle(Color.inkSoft)
            Button("Done", action: close).buttonStyle(PrimaryButtonStyle(fillsWidth: true))
        }
    }

    private func failed(_ reason: String) -> some View {
        message {
            Text("Couldn’t get the recipe").textStyle(.title).foregroundStyle(Color.ink)
            Text(reason).textStyle(.body).foregroundStyle(Color.inkSoft)
        }
    }

    /// Centered, and scrolls when large text doesn't fit.
    private func message(@ViewBuilder _ content: () -> some View) -> some View {
        let stack = VStack(spacing: 16, content: content)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(24)
        return ViewThatFits(in: .vertical) {
            stack
            ScrollView { stack }
        }
    }

    @ViewBuilder
    private func lines(_ title: String, _ lines: [String], isNumbered: Bool = false) -> some View {
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(title).textStyle(.cardTitle).foregroundStyle(Color.ink).accessibilityAddTraits(.isHeader)
                ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                    Text(isNumbered ? "\(index + 1). \(line)" : line).textStyle(.body).foregroundStyle(Color.inkSoft)
                }
            }
        }
    }

    private func details(_ draft: RecipeDraft) -> String {
        let time = RecipeFormat.minutes((draft.prepTime ?? 0) + (draft.cookTime ?? 0))
        let serves = draft.serves.map { "Serves \($0)" } ?? ""
        return [draft.story, time, serves].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private func keep(_ draft: RecipeDraft) {
        do {
            guard let inbox = SharedInbox.shared else { throw CocoaError(.fileWriteUnknown) }
            try inbox.add(draft)
            phase = .kept(draft)
        } catch {
            saveFailed = true
        }
    }
}
