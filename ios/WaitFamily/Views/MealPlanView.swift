import SwiftUI

/// What the family is cooking, a week at a time starting today.
struct MealPlanView: View {
    /// A planned recipe that was opened, with the amount it was planned for.
    struct Opened: Hashable {
        let recipe: Recipe
        let scale: ServingScale
    }

    /// The meals being shopped for. Kept apart from the plan, which changes while the sheet is still open.
    private struct Shopping: Identifiable {
        let id = UUID()
        let meals: [PlannedMeal]
    }

    @Environment(MealPlan.self) private var plan
    @Environment(RecipeStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @State private var today = PlanDay.today
    /// Weeks from today. Earlier ones are negative.
    @State private var week = 0
    @State private var adding: PlanDay?
    @State private var editing: PlannedMeal?
    @State private var shopping: Shopping?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Meal plan")
                    .textStyle(.largeTitle)
                    .foregroundStyle(Color.ink)
                    .accessibilityAddTraits(.isHeader)
                weekPicker
                if week >= 0, !meals.isEmpty { groceries }
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(days) { section(for: $0) }
                }
            }
            .padding(.horizontal, Metrics.gutter)
            .padding(.vertical, 20)
        }
        .background(Color.cream)
        .toolbarVisibility(.hidden, for: .navigationBar)
        .sheet(item: $adding) { PlanRecipePicker(day: $0) }
        .sheet(item: $editing) { meal in
            if let recipe = plan.recipe(for: meal) {
                PlanMealSheet(recipe: recipe, scale: plan.scale(for: meal), meal: meal)
            }
        }
        .sheet(item: $shopping) { shopping in
            GrocerySheet(portions: plan.portions(for: shopping.meals), skipsChecked: false) {
                // If this can't be saved, the button just offers the same meals again.
                try? plan.markGroceriesAdded(for: shopping.meals)
            }
        }
        .onChange(of: scenePhase) { _, phase in if phase == .active { today = .today } }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
            today = .today
        }
        .task { await store.refreshIfStale() }
    }

    private var days: [PlanDay] { today.adding(week * 7).days(7) }

    private var meals: [PlannedMeal] { days.flatMap { plan.meals(on: $0) } }

    private var weekPicker: some View {
        let first = days[0], last = days[6]
        return HStack(spacing: 8) {
            weekButton("Earlier week", icon: "chevron.left") { week -= 1 }
                .disabled(week <= 0 && !plan.meals.contains { $0.day < first })
            VStack(spacing: 2) {
                if week == 0 { Text("Next 7 days").textStyle(.bodyBold).foregroundStyle(Color.ink) }
                Text("\(first.monthAndDay) – \(last.monthAndDay)")
                    .textStyle(week == 0 ? .caption : .bodyBold)
                    .foregroundStyle(week == 0 ? Color.inkFaint : .ink)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
            weekButton("Later week", icon: "chevron.right") { week += 1 }
        }
    }

    private func weekButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { PlanIcon(name: icon) }.accessibilityLabel(title)
    }

    @ViewBuilder
    private var groceries: some View {
        let needed = meals.filter { !$0.hasGroceries }
        if needed.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text("You’ve added groceries for these meals.")
                    .textStyle(.label)
                    .foregroundStyle(Color.sage)
                    .accessibilityIdentifier("groceries-added")
                Button("Add them again") { shopping = Shopping(meals: meals) }
                    .textStyle(.label)
                    .foregroundStyle(Color.accentInk)
                    .frame(minHeight: Metrics.tapTarget)
            }
        } else {
            Button { shopping = Shopping(meals: needed) } label: {
                Label(groceryTitle(needed.count), systemImage: "cart")
            }
            .buttonStyle(PrimaryButtonStyle(fillsWidth: true))
        }
    }

    private func groceryTitle(_ count: Int) -> String {
        let more = count < meals.count ? "more " : ""
        return "Add groceries for \(count) \(more)\(count == 1 ? "meal" : "meals")"
    }

    private func section(for day: PlanDay) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(day.name(today: today)).textStyle(.title).foregroundStyle(Color.ink)
                    Text(day.monthAndDay).textStyle(.caption).foregroundStyle(Color.inkFaint)
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                if day >= today {
                    Button { adding = day } label: { PlanIcon(name: "plus") }
                        .accessibilityLabel("Add a meal for \(day.name(today: today))")
                        .accessibilityIdentifier("add-meal")
                }
            }
            .padding(.vertical, 12)
            ForEach(plan.meals(on: day)) { row(for: $0) }
        }
        .overlay(alignment: .bottom) { Color.line.frame(height: 1) }
    }

    @ViewBuilder
    private func row(for meal: PlannedMeal) -> some View {
        if let recipe = plan.recipe(for: meal) {
            let scale = plan.scale(for: meal)
            HStack(spacing: 8) {
                NavigationLink(value: Opened(recipe: recipe, scale: scale)) {
                    RecipeRow(recipe: recipe, amount: scale.label) {}
                        .dynamicTypeSize(...DynamicTypeSize.accessibility3) // Any larger and long words break in two.
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("planned-meal")
                Button { editing = meal } label: { PlanIcon(name: "ellipsis") }
                    .accessibilityLabel("Change \(recipe.title)")
                    .accessibilityIdentifier("change-meal")
            }
        }
    }
}

private struct PlanIcon: View {
    let name: String
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Image(systemName: name)
            .fontWeight(.semibold)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1) // Any larger and the icon outgrows its circle.
            .frame(width: Metrics.tapTarget, height: Metrics.tapTarget)
            .foregroundStyle(Color.accentInk)
            .background(Color.accentSoft, in: .circle)
            .opacity(isEnabled ? 1 : 0.4)
    }
}
