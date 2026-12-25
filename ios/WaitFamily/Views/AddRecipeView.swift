import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// Ways to bring a recipe in. Each one ends in the form, so a person checks it before it is kept or sent.
struct AddRecipeView: View {
    private enum Page: Hashable {
        case form(RecipeDraft)
        case paste
        case pick([RecipeDraft])
    }

    @Environment(AppRouter.self) private var router
    let request: AppRouter.AddRequest
    @State private var path: [Page] = []
    @State private var link = ""
    @State private var photos: [PhotosPickerItem] = []
    @State private var showsCamera = false
    @State private var showsPhotos = false
    @State private var showsFiles = false
    @State private var progress: String?
    @State private var work: Task<Void, Never>?
    @State private var failure: String?

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if case .edit(let recipe) = request {
                    RecipeForm(draft: RecipeDraft(recipe), existing: recipe, leave: leave)
                } else {
                    sources
                }
            }
            .navigationDestination(for: Page.self) { page in
                switch page {
                case .form(let draft): RecipeForm(draft: draft, leave: leave)
                case .paste: PasteRecipeView { open(TextRecipe.draft(from: $0)) }
                case .pick(let drafts): PickRecipesView(drafts: drafts) { path.append(.form($0)) }
                }
            }
        }
        .tint(.accent)
        .preferredColorScheme(.light)
        .interactiveDismissDisabled(!path.isEmpty || progress != nil)
        .task {
            if case .file(let url) = request { importFile(url) }
        }
        .onDisappear { work?.cancel() }
    }

    private func leave() {
        if path.isEmpty { router.adding = nil } else { path.removeLast() }
    }

    private var sources: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Bring one in, check it over, then keep it on your phone or send it to the family.")
                    .textStyle(.body)
                    .foregroundStyle(Color.inkSoft)
                linkField
                VStack(spacing: 0) {
                    if DocumentCamera.isAvailable {
                        source("Take a photo", detail: "A recipe card or a cookbook page", icon: "camera") { showsCamera = true }
                    }
                    source("Choose photos", detail: "Up to 4, such as both sides of a card", icon: "photo") { showsPhotos = true }
                    source("Paste the text", detail: "From a message, an email or a website", icon: "doc.on.clipboard") { path.append(.paste) }
                    source("Paprika or Mela", detail: "Open a file exported from either app", icon: "square.and.arrow.down") { showsFiles = true }
                    source("Type it in", detail: "Start with a blank recipe", icon: "pencil") { path.append(.form(RecipeDraft())) }
                }
            }
            .padding(.horizontal, Metrics.gutter)
            .padding(.vertical, 20)
        }
        .background(Color.cream)
        .navigationTitle("Add a recipe")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { router.adding = nil } }
        }
        .disabled(progress != nil)
        .overlay { if let progress { progressCard(progress) } }
        .alert("Couldn’t import that", isPresented: Binding { failure != nil } set: { if !$0 { failure = nil } }) {
            Button("OK") {}
        } message: {
            Text(failure ?? "")
        }
        .photosPicker(isPresented: $showsPhotos, selection: $photos, maxSelectionCount: 4, matching: .images)
        .onChange(of: photos) { _, chosen in
            guard !chosen.isEmpty else { return }
            photos = []
            run("Reading the photo") {
                var data: [Data] = []
                for item in chosen {
                    if let photo = try await item.loadTransferable(type: Data.self) { data.append(photo) }
                }
                try await readPhotos(data)
            }
        }
        .fileImporter(
            isPresented: $showsFiles,
            allowedContentTypes: RecipeFiles.extensions.compactMap { UTType(filenameExtension: $0) }
        ) { result in
            switch result {
            case .success(let url): importFile(url)
            case .failure(let error): failure = error.localizedDescription
            }
        }
        .fullScreenCover(isPresented: $showsCamera) {
            DocumentCamera { pages in
                showsCamera = false
                if !pages.isEmpty { run("Reading the photo") { try await readPhotos(pages) } }
            }
            .ignoresSafeArea()
        }
    }

    private var linkField: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("From a website").textStyle(.cardTitle).foregroundStyle(Color.ink)
            TextField("Recipe link", text: $link, prompt: Text("Paste a recipe link").foregroundStyle(Color.inkFaint))
                .textStyle(.body)
                .foregroundStyle(Color.ink)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.go)
                .onSubmit(importLink)
                .padding(.horizontal, 14)
                .frame(minHeight: 52)
                .background(Color.paper, in: .rect(cornerRadius: Metrics.radius))
                .overlay { RoundedRectangle(cornerRadius: Metrics.radius).strokeBorder(Color.lineStrong, lineWidth: 1.5) }
                .accessibilityLabel("Recipe link")
                .accessibilityIdentifier("recipe-link")
            Button("Get the recipe", action: importLink)
                .buttonStyle(PrimaryButtonStyle(fillsWidth: true))
                .disabled(link.trimmed.isEmpty)
                .opacity(link.trimmed.isEmpty ? 0.45 : 1)
        }
    }

    private func source(_ title: String, detail: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .foregroundStyle(Color.accentInk)
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1) // Any larger and the icon outgrows its circle.
                    .frame(width: Metrics.tapTarget, height: Metrics.tapTarget)
                    .background(Color.accentSoft, in: .circle)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).textStyle(.bodyBold).foregroundStyle(Color.ink)
                    Text(detail).textStyle(.caption).foregroundStyle(Color.inkFaint)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 12)
            .contentShape(.rect)
            .overlay(alignment: .bottom) { Color.line.frame(height: 1) }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    private func progressCard(_ message: String) -> some View {
        VStack(spacing: 14) {
            ProgressView()
            Text(message).textStyle(.bodyBold).foregroundStyle(Color.ink)
            Button("Stop") {
                work?.cancel()
                progress = nil
            }
            .textStyle(.label)
            .foregroundStyle(Color.accentInk)
            .frame(minWidth: Metrics.tapTarget, minHeight: Metrics.tapTarget)
        }
        .padding(24)
        .background(Color.paper, in: .rect(cornerRadius: Metrics.radius))
        .overlay { RoundedRectangle(cornerRadius: Metrics.radius).strokeBorder(Color.lineStrong, lineWidth: 1.5) }
    }

    private func importLink() {
        guard let url = RecipeLink.url(in: link) else {
            failure = "That doesn’t look like a web link. Copy the page’s address from Safari and paste it here."
            return
        }
        run("Getting the recipe") { path.append(.form(try await RecipePageLoader.draft(at: url))) }
    }

    private func readPhotos(_ photos: [Data]) async throws {
        let text = try await PhotoText.read(photos)
        try Task.checkCancellation()
        open(TextRecipe.draft(from: text, isPhoto: true))
    }

    private func importFile(_ url: URL) {
        run("Opening the file") {
            let drafts = try await Self.drafts(inFileAt: url)
            try Task.checkCancellation()
            path.append(drafts.count == 1 ? .form(drafts[0]) : .pick(drafts))
        }
    }

    /// Off the main thread, because an export can hold hundreds of recipes.
    @concurrent
    private static func drafts(inFileAt url: URL) async throws -> [RecipeDraft] {
        let isScoped = url.startAccessingSecurityScopedResource()
        defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
        return try RecipeFiles.drafts(in: Data(contentsOf: url, options: .mappedIfSafe))
    }

    private func open(_ draft: RecipeDraft) {
        if draft.isEmpty {
            failure = "There was no text to read. Try again with a sharper, closer photo or different text."
        } else {
            path.append(.form(draft))
        }
    }

    private func run(_ message: String, _ action: @escaping @MainActor () async throws -> Void) {
        work?.cancel()
        progress = message
        work = Task {
            do {
                try await action()
            } catch {
                if !Task.isCancelled { failure = error.localizedDescription }
            }
            // A stopped import must not hide the one that replaced it.
            if !Task.isCancelled { progress = nil }
        }
    }
}

private struct PasteRecipeView: View {
    let onContinue: (String) -> Void
    @State private var text = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(spacing: 14) {
            TextEditor(text: $text)
                .textStyle(.body)
                .foregroundStyle(Color.ink)
                .focused($isFocused)
                .scrollContentBackground(.hidden)
                .padding(10)
                .background(Color.paper, in: .rect(cornerRadius: Metrics.radius))
                .overlay { RoundedRectangle(cornerRadius: Metrics.radius).strokeBorder(Color.lineStrong, lineWidth: 1.5) }
                .overlay(alignment: .topLeading) {
                    if text.isEmpty {
                        Text("Paste the whole recipe here. It gets sorted into ingredients and steps.")
                            .textStyle(.body)
                            .foregroundStyle(Color.inkFaint)
                            .padding(18)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .accessibilityLabel("Recipe text")
            Button("Continue") { onContinue(text) }
                .buttonStyle(PrimaryButtonStyle(fillsWidth: true))
                .disabled(text.trimmed.isEmpty)
                .opacity(text.trimmed.isEmpty ? 0.45 : 1)
        }
        .padding(Metrics.gutter)
        .background(Color.cream)
        .navigationTitle("Paste the text")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { isFocused = true }
    }
}

/// The recipes found in an exported file: keep them all, or open one to check or send it.
private struct PickRecipesView: View {
    @Environment(AppRouter.self) private var router
    @Environment(SavedRecipes.self) private var saved
    let drafts: [RecipeDraft]
    let onPick: (RecipeDraft) -> Void
    @State private var saveFailed = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Keep them all on your phone, or tap one to check it or send it to the family.")
                    .textStyle(.body)
                    .foregroundStyle(Color.inkSoft)
                Button("Keep all \(drafts.count) on my phone", action: keepAll)
                    .buttonStyle(PrimaryButtonStyle(fillsWidth: true))
                LazyVStack(spacing: 0) {
                    ForEach(drafts) { draft in
                        Button { onPick(draft) } label: {
                            HStack {
                                Text(draft.title).textStyle(.cardTitle).foregroundStyle(Color.ink).multilineTextAlignment(.leading)
                                Spacer(minLength: 8)
                                Image(systemName: "chevron.right").foregroundStyle(Color.inkFaint).accessibilityHidden(true)
                            }
                            .frame(minHeight: 56)
                            .contentShape(.rect)
                            .overlay(alignment: .bottom) { Color.line.frame(height: 1) }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(Metrics.gutter)
        }
        .background(Color.cream)
        .navigationTitle("\(drafts.count) recipes")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Couldn’t keep every recipe", isPresented: $saveFailed) {
            Button("OK") { router.showSaved() }
        } message: {
            Text("Your iPhone may be out of space. The ones that fit are in Saved.")
        }
    }

    private func keepAll() {
        do {
            // Newest first in Saved, so going backwards keeps the file's order.
            for draft in drafts.reversed() { try saved.keep(draft) }
            router.showSaved()
        } catch {
            saveFailed = true
        }
    }
}

struct AddRecipeButton: View {
    @Environment(AppRouter.self) private var router

    var body: some View {
        Button { router.adding = .new } label: {
            Image(systemName: "plus")
                .fontWeight(.semibold)
                .dynamicTypeSize(...DynamicTypeSize.accessibility1) // Any larger and the icon outgrows its circle.
                .frame(width: Metrics.tapTarget, height: Metrics.tapTarget)
                .foregroundStyle(.white)
                .background(Color.accent, in: .circle)
        }
        .accessibilityLabel("Add a recipe")
    }
}
