import SwiftUI

/// Notes from family who made the recipe, and the button to add one.
struct MadeThisSection: View {
    let recipe: Recipe
    let notes: [MadeThisNote]
    let onMadeThis: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Made it?")
                .textStyle(.title)
                .foregroundStyle(Color.ink)
                .accessibilityAddTraits(.isHeader)
            Text(recipe.timesMade > 0 ? "Tell the family how it went." : "Be the first to make it.")
                .textStyle(.body)
                .foregroundStyle(Color.inkSoft)
            Button(action: onMadeThis) { Label("I made this", systemImage: "heart") }
                .buttonStyle(SecondaryButtonStyle())
            ForEach(notes) { note in
                VStack(alignment: .leading, spacing: 4) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(note.name ?? "Someone in the family").textStyle(.bodyBold).foregroundStyle(Color.ink)
                        if let month = note.month() {
                            Text(month).textStyle(.caption).foregroundStyle(Color.inkFaint)
                        }
                        if let text = note.note {
                            Text(text).textStyle(.body).foregroundStyle(Color.inkSoft)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    QuietLink("Report this note", to: SiteLink.report(recipe: recipe.id, note: note.id))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(Color.linen, in: .rect(cornerRadius: Metrics.radius))
            }
        }
        .padding(.top, 24)
        .overlay(alignment: .top) { Color.line.frame(height: 1) }
    }
}

/// Counts the recipe as made, with an optional name and note.
struct MadeThisForm: View {
    let recipe: Recipe

    @Environment(RecipeStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @AppStorage("madeThisName") private var savedName = ""
    @State private var name = ""
    @State private var note = ""
    @State private var isSending = false
    @State private var errorMessage: String?
    @State private var result: MadeThisResult?

    var body: some View {
        NavigationStack {
            ScrollView {
                Group {
                    if let result { thanks(result) } else { form }
                }
                .padding(.horizontal, Metrics.gutter)
                .padding(.vertical, 20)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color.cream)
            .navigationTitle("I made this")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if result == nil {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }.disabled(isSending)
                    }
                }
            }
        }
        .interactiveDismissDisabled(isSending)
        .sensoryFeedback(.success, trigger: result) { _, new in new != nil }
        .onAppear { name = savedName }
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(recipe.title).textStyle(.title).foregroundStyle(Color.ink)
            field("Your name (optional)", prompt: "e.g., Grandma Sandra", text: $name, limit: MadeThisNote.nameLimit)
                .textContentType(.givenName)
            field(
                "How did it go? (optional)", prompt: "Doubled the garlic, everyone loved it…",
                text: $note, limit: MadeThisNote.noteLimit, lines: 4
            )
            Text("Names and notes show on the recipe after a quick look by an admin.")
                .textStyle(.caption)
                .foregroundStyle(Color.inkFaint)
            if let errorMessage {
                Text(errorMessage).textStyle(.label).foregroundStyle(Color.accentInk)
            }
            Button(isSending ? "Sending…" : "I made it!", action: send)
                .buttonStyle(PrimaryButtonStyle(fillsWidth: true))
                .disabled(isSending)
        }
    }

    private func field(
        _ title: String, prompt: String, text: Binding<String>, limit: Int, lines: Int = 1
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).textStyle(.label).foregroundStyle(Color.ink).accessibilityHidden(true)
            TextField(
                title, text: text, prompt: Text(prompt).foregroundStyle(Color.inkFaint), axis: lines > 1 ? .vertical : .horizontal
            )
            .accessibilityLabel(title) // With a prompt, the title alone isn't read out.
            .lineLimit(lines...max(lines, 10))
            .textStyle(.body)
            .foregroundStyle(Color.ink)
            .padding(14)
            .background(Color.paper, in: .rect(cornerRadius: Metrics.radius))
            .overlay { RoundedRectangle(cornerRadius: Metrics.radius).strokeBorder(Color.lineStrong, lineWidth: 1.5) }
            .onChange(of: text.wrappedValue) { _, new in
                if new.count > limit { text.wrappedValue = String(new.prefix(limit)) }
            }
        }
    }

    private func thanks(_ result: MadeThisResult) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "heart.fill")
                .font(.largeTitle)
                .foregroundStyle(Color.accent)
                .accessibilityHidden(true)
            Text("Thank you!").textStyle(.title).foregroundStyle(Color.ink)
            Text(result.notePending ? "Your note will show on the recipe once it’s approved." : "We counted it.")
                .textStyle(.body)
                .foregroundStyle(Color.inkSoft)
                .multilineTextAlignment(.center)
            Button("Done") { dismiss() }
                .buttonStyle(PrimaryButtonStyle(fillsWidth: true))
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 24)
    }

    private func send() {
        isSending = true
        errorMessage = nil
        Task {
            defer { isSending = false }
            do throws(RecipeAPI.Failure) {
                result = try await store.recordMade(recipe, name: name, note: note)
                savedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
            } catch {
                errorMessage = error.errorDescription
            }
        }
    }
}
