import SwiftUI
import UIKit

/// Picks which ingredients to buy and adds them to a list in Apple Reminders.
struct GrocerySheet: View {
    private let portions: [RecipePortion]
    private let lines: [GroceryLine]
    private let skipsChecked: Bool
    private let onAdded: () -> Void

    @Environment(CookProgress.self) private var progress
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var reminders = GroceryReminders()
    @State private var picked: Set<GroceryLine.ID> = []
    @State private var isChoosingList = false
    @State private var isAdding = false
    @State private var isNotAllowed = false
    @State private var errorMessage: String?
    @State private var result: GroceryMerge?

    /// `skipsChecked` leaves out ingredients checked off on the recipe. Turn it off for meals on later days,
    /// because those checks are from the last time it was cooked.
    init(portions: [RecipePortion], skipsChecked: Bool = true, onAdded: @escaping () -> Void = {}) {
        self.portions = portions
        self.skipsChecked = skipsChecked
        self.onAdded = onAdded
        lines = GroceryLine.lines(for: portions)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                Group {
                    if let result { finished(result) } else { choices }
                }
                .padding(.horizontal, Metrics.gutter)
                .padding(.vertical, 20)
            }
            // Starts the finished screen at the top, however far down the ingredients were.
            .id(result == nil)
            .background(Color.cream)
            .safeAreaInset(edge: .bottom, spacing: 0) { if result == nil { addBar } }
            .navigationTitle("Grocery list")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(isPresented: $isChoosingList) {
                GroceryListPicker(reminders: reminders) { isChoosingList = false }
            }
            .toolbar {
                if result == nil {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }.disabled(isAdding)
                    }
                }
            }
        }
        .tint(.accent)
        .interactiveDismissDisabled(isAdding)
        .sensoryFeedback(.success, trigger: result) { _, new in new != nil }
        .onAppear { picked = Set(lines.filter(isNeeded).map(\.id)) }
        .onChange(of: scenePhase) { _, phase in if phase == .active { reminders.refresh() } }
        .alert("Reminders needs your permission", isPresented: $isNotAllowed) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            Button("Not now", role: .cancel) {}
        } message: {
            Text("Turn on Reminders for Wait Family in Settings to add groceries to your list.")
        }
    }

    /// Lines for the same thing count once, matching what is added.
    private var pickedItems: [GroceryItem] { GroceryItem.items(from: lines.filter { picked.contains($0.id) }) }

    /// Skips tap water and anything already checked off on the recipe.
    private func isNeeded(_ line: GroceryLine) -> Bool {
        let recipe = portions[line.id.portion].recipe
        let isChecked = skipsChecked && progress.isChecked(line.id.line, in: .ingredients, of: recipe)
        return !isChecked && !GroceryName(line: line.text.text).isWater
    }

    private var choices: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Uncheck anything you already have.").textStyle(.body).foregroundStyle(Color.inkSoft)
            ForEach(portions.indices, id: \.self) { index in
                VStack(alignment: .leading, spacing: 0) {
                    Text(portions[index].recipe.title)
                        .textStyle(.title)
                        .foregroundStyle(Color.ink)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(lines.filter { $0.id.portion == index }) { row($0) }
                }
            }
        }
        .sensoryFeedback(.selection, trigger: picked)
    }

    private func row(_ line: GroceryLine) -> some View {
        let isPicked = picked.contains(line.id)
        return Button {
            if isPicked { picked.remove(line.id) } else { picked.insert(line.id) }
        } label: {
            HStack(spacing: 12) {
                CheckBox(isChecked: isPicked)
                EmphasizedText(ingredient: line.text)
                    .foregroundStyle(isPicked ? Color.ink : .inkFaint)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 11)
            .contentShape(.rect)
            .overlay(alignment: .bottom) { Color.line.frame(height: 1) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(line.text.text)
        .accessibilityValue(isPicked ? "On the list" : "Not needed")
        .accessibilityIdentifier("grocery-line")
    }

    private var addBar: some View {
        VStack(spacing: 8) {
            if let errorMessage {
                Text(errorMessage).textStyle(.label).foregroundStyle(Color.accentInk)
            }
            if let list = reminders.chosen {
                Button { add(to: list) } label: {
                    Text(isAdding ? "Adding…" : "Add \(pickedItems.count) to \(list.title)")
                }
                .buttonStyle(PrimaryButtonStyle(fillsWidth: true))
                .disabled(isAdding || picked.isEmpty)
                Button("Use a different list") { isChoosingList = true }
                    .textStyle(.label)
                    .foregroundStyle(Color.accentInk)
                    .frame(minHeight: Metrics.tapTarget)
                    .disabled(isAdding)
            } else {
                Button("Choose a Reminders list", action: chooseList)
                    .buttonStyle(PrimaryButtonStyle(fillsWidth: true))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, Metrics.gutter)
        .padding(.vertical, 12)
        .background(Color.cream)
        .overlay(alignment: .top) { Color.line.frame(height: 1) }
        // The bar is always on screen, so it stops growing before it crowds out the ingredients.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private func finished(_ result: GroceryMerge) -> some View {
        VStack(spacing: 16) {
            Image(systemName: "cart.fill")
                .font(.largeTitle)
                .foregroundStyle(Color.accent)
                .accessibilityHidden(true)
            Text("On your list").textStyle(.title).foregroundStyle(Color.ink)
            Text(result.summary)
                .textStyle(.body)
                .foregroundStyle(Color.inkSoft)
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("grocery-summary")
            Text("Open Reminders to see it. The amounts are under each item.")
                .textStyle(.body)
                .foregroundStyle(Color.inkSoft)
                .multilineTextAlignment(.center)
            Button("Done") { dismiss() }
                .buttonStyle(PrimaryButtonStyle(fillsWidth: true))
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 24)
    }

    private func chooseList() {
        errorMessage = nil
        Task {
            do throws(GroceryReminders.Problem) {
                try await reminders.authorize()
                isChoosingList = true
            } catch {
                show(error)
            }
        }
    }

    private func add(to list: GroceryReminders.List) {
        isAdding = true
        errorMessage = nil
        let items = pickedItems
        Task {
            defer { isAdding = false }
            do throws(GroceryReminders.Problem) {
                result = try await reminders.add(items, to: list)
                onAdded()
            } catch {
                show(error)
            }
        }
    }

    private func show(_ problem: GroceryReminders.Problem) {
        switch problem {
        case .notAllowed: isNotAllowed = true
        case .listIsGone: errorMessage = "That list isn’t in Reminders anymore. Choose another."
        case .failed: errorMessage = "Reminders couldn’t save these. Please try again."
        }
    }
}

private struct GroceryListPicker: View {
    let reminders: GroceryReminders
    let onChoose: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Sort by aisle").textStyle(.cardTitle).foregroundStyle(Color.ink)
                    Text("""
                    Reminders sorts a list by aisle when its type is Groceries. To make one, open Reminders, tap Add List, \
                    name it, tap List Type, then Groceries. Then come back and pick it here. List Type only shows when iCloud is on \
                    for Reminders.
                    """)
                    .textStyle(.body)
                    .foregroundStyle(Color.inkSoft)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(Color.linen, in: .rect(cornerRadius: Metrics.radius))
                VStack(spacing: 0) {
                    ForEach(reminders.lists) { row($0) }
                }
                if reminders.lists.isEmpty {
                    Text("There are no lists in Reminders yet.").textStyle(.body).foregroundStyle(Color.inkFaint)
                }
            }
            .padding(.horizontal, Metrics.gutter)
            .padding(.vertical, 20)
        }
        .background(Color.cream)
        .navigationTitle("Choose a list")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ list: GroceryReminders.List) -> some View {
        let isChosen = list.id == reminders.chosenID
        return Button {
            reminders.choose(list)
            onChoose()
        } label: {
            HStack(spacing: 12) {
                Text(list.title)
                    .textStyle(.body)
                    .foregroundStyle(Color.ink)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if isChosen { Image(systemName: "checkmark").foregroundStyle(Color.accent).accessibilityHidden(true) }
            }
            .frame(minHeight: 52)
            .contentShape(.rect)
            .overlay(alignment: .bottom) { Color.line.frame(height: 1) }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .accessibilityIdentifier("reminders-list")
    }
}
