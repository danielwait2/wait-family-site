import SwiftUI

/// Every field of a recipe, whether typed in, imported or already kept on the phone.
struct RecipeForm: View {
    @Environment(AppRouter.self) private var router
    @Environment(SavedRecipes.self) private var saved
    /// Shared with "I made this", so the name is only typed once.
    @AppStorage("madeThisName") private var name = ""
    private let original: RecipeDraft
    private let existing: Recipe?
    private let leave: () -> Void
    @State private var draft: RecipeDraft
    @State private var isSending = false
    @State private var wasSent = false
    @State private var asksToDiscard = false
    @State private var asksToDelete = false
    @State private var message: String?

    /// `existing` is the phone-only recipe being edited, if there is one.
    init(draft: RecipeDraft, existing: Recipe? = nil, leave: @escaping () -> Void) {
        original = draft
        self.existing = existing
        self.leave = leave
        _draft = State(initialValue: draft)
    }

    private var isImported: Bool { existing == nil && !original.isEmpty }

    var body: some View {
        Group {
            if wasSent { sent } else { form }
        }
        .background(Color.cream)
        .navigationTitle(wasSent ? "Sent" : existing != nil ? "Edit recipe" : isImported ? "Check it over" : "New recipe")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden()
        .interactiveDismissDisabled()
        .toolbar {
            if !wasSent {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if draft == RecipeDraft() || (existing != nil && draft == original) { leave() } else { asksToDiscard = true }
                    }
                    .disabled(isSending)
                }
            }
        }
        .alert(existing == nil ? "Discard this recipe?" : "Discard your changes?", isPresented: $asksToDiscard) {
            Button("Discard", role: .destructive, action: leave)
            Button("Keep editing", role: .cancel) {}
        }
    }

    private var form: some View {
        Form {
            if isImported {
                Text("Imports can miss things. Check the amounts, temperatures and times before you cook from it.")
                    .textStyle(.label)
                    .foregroundStyle(Color.sage)
                    .listRowBackground(Color.sageSoft)
            }
            section("Name") {
                TextField("Name", text: $draft.title, prompt: prompt("Grandma’s apple pie"), axis: .vertical)
                    .accessibilityLabel("Name")
                    .accessibilityIdentifier("recipe-name")
            }
            section("Ingredients", footer: "One per line. End a line with a colon to make it a heading, like “For the sauce:”.") {
                TextField("Ingredients", text: $draft.ingredients, prompt: prompt("2 cups flour"), axis: .vertical)
                    .accessibilityLabel("Ingredients")
                    .lineLimit(4...)
                    .accessibilityIdentifier("recipe-ingredients")
            }
            section("Steps", footer: "One per line.") {
                TextField("Steps", text: $draft.steps, prompt: prompt("Heat the oven to 350°F."), axis: .vertical)
                    .accessibilityLabel("Steps")
                    .lineLimit(4...)
                    .accessibilityIdentifier("recipe-steps")
            }
            section("Details") {
                LabeledContent("Category") {
                    // A plain Picker shows the choice in the system font.
                    Menu {
                        Picker("Category", selection: $draft.category) {
                            ForEach(RecipeCategory.allCases) { Text($0.label).tag($0) }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text(draft.category.label)
                            Image(systemName: "chevron.up.chevron.down").imageScale(.small)
                        }
                        .textStyle(.body)
                        .foregroundStyle(Color.accentInk)
                    }
                    .accessibilityLabel("Category")
                    .accessibilityValue(draft.category.label)
                }
                number("Prep minutes", $draft.prepTime)
                number("Cook minutes", $draft.cookTime)
                number("Serves", $draft.serves)
            }
            section("The story behind it") {
                TextField("Story", text: $draft.story, prompt: prompt("Where it came from"), axis: .vertical)
                    .accessibilityLabel("Story")
                    .lineLimit(2...)
                    .accessibilityIdentifier("recipe-story")
            }
            Section {
                Button(existing == nil ? "Keep on my phone" : "Save changes", action: keep)
                    .buttonStyle(PrimaryButtonStyle(fillsWidth: true))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            } footer: {
                Text("It goes in Saved and works offline. Only you can see it.").textStyle(.caption).foregroundStyle(Color.inkFaint)
            }
            section(
                "Share with the family",
                footer: "An admin takes a quick look before it goes on thewaitfamily.com. Your name and the recipe will be public there."
            ) {
                TextField("Your name", text: $name, prompt: prompt("Your name"))
                    .accessibilityLabel("Your name")
                    .textContentType(.name)
                Button(action: send) {
                    HStack(spacing: 10) {
                        if isSending { ProgressView() }
                        Text(isSending ? "Sending" : "Send to the family")
                    }
                }
                .buttonStyle(SecondaryButtonStyle())
                .listRowSeparator(.hidden)
            }
            if existing != nil {
                Button("Delete from my phone", role: .destructive) { asksToDelete = true }
                    .textStyle(.body)
                    .listRowBackground(Color.paper)
            }
        }
        .textStyle(.body)
        .foregroundStyle(Color.ink)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .disabled(isSending)
        .alert("Not quite yet", isPresented: Binding { message != nil } set: { if !$0 { message = nil } }) {
            Button("OK") {}
        } message: {
            Text(message ?? "")
        }
        .alert("Delete this recipe?", isPresented: $asksToDelete) {
            Button("Delete", role: .destructive, action: delete)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("It’s only on this phone, so it can’t be brought back.")
        }
    }

    private var sent: some View {
        VStack(spacing: 16) {
            Image(systemName: "paperplane.fill").font(.largeTitle).foregroundStyle(Color.sage).accessibilityHidden(true)
            Text("Thank you!").textStyle(.title).foregroundStyle(Color.ink)
            Text("“\(draft.title.trimmed)” is waiting for an admin to approve it. After that it shows up for everyone.")
                .textStyle(.body)
                .foregroundStyle(Color.inkSoft)
                .multilineTextAlignment(.center)
            Button("Done") { router.adding = nil }
                .buttonStyle(PrimaryButtonStyle(fillsWidth: true))
            if existing == nil {
                Button("Keep a copy on my phone", action: keep)
                    .buttonStyle(SecondaryButtonStyle())
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func section<Content: View>(
        _ title: String, footer: String? = nil, @ViewBuilder content: () -> Content
    ) -> some View {
        Section {
            content().listRowBackground(Color.paper)
        } header: {
            Text(title).textStyle(.label).textCase(nil).foregroundStyle(Color.inkSoft)
        } footer: {
            if let footer { Text(footer).textStyle(.caption).foregroundStyle(Color.inkFaint) }
        }
    }

    private func number(_ title: String, _ value: Binding<Int?>) -> some View {
        LabeledContent(title) {
            TextField(title, value: value, format: .number.grouping(.never), prompt: prompt("–"))
                .accessibilityLabel(title)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
        }
    }

    private func prompt(_ text: String) -> Text { Text(text).foregroundStyle(Color.inkFaint) }

    private func keep() {
        if let problem = draft.problem(for: .phone) {
            message = problem
            return
        }
        do {
            let recipe = try saved.keep(draft, replacing: existing)
            if existing == nil { router.showSaved(recipe) } else { router.adding = nil }
        } catch {
            message = "It couldn’t be saved. Your iPhone may be out of space."
        }
    }

    private func send() {
        if let problem = draft.problem(for: .family) {
            message = problem
            return
        }
        isSending = true
        Task {
            defer { isSending = false }
            do {
                try await RecipeAPI().submit(draft, from: name)
                wasSent = true
            } catch {
                message = error.localizedDescription
            }
        }
    }

    private func delete() {
        guard let existing else { return }
        do {
            try saved.remove(existing)
            router.savedPath.removeAll { $0.id == existing.id }
            router.adding = nil
        } catch {
            message = "It couldn’t be deleted. Please try again."
        }
    }
}
