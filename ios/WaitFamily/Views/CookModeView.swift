import SwiftUI
import UIKit

/// One step at a time in large type. The screen stays on while this is open.
struct CookModeView: View {
    /// The recipe as it was when cooking started, so a refresh can't change the steps midway.
    struct Session: Identifiable {
        let id = UUID()
        let recipe: Recipe
        let factor: Double
    }

    let session: Session
    /// Runs when the last step is done, but not when cook mode is closed early.
    var onFinish: () -> Void = {}

    @Environment(CookProgress.self) private var progress
    @Environment(KitchenTimers.self) private var timers
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var step: Int?
    @State private var showsIngredients = false
    @State private var handsFree = HandsFree(listener: .forCooking)
    /// What the last spoken command did.
    @State private var reply: String?

    private var recipe: Recipe { session.recipe }
    private var current: Int { step ?? progress.nextStep(in: recipe) }
    private var isLast: Bool { current == recipe.steps.count - 1 }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            progressBar
            TabView(selection: Binding(get: { current }, set: { step = $0 })) {
                ForEach(Array(recipe.steps.enumerated()), id: \.offset) { index, text in
                    page(index, text).tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            TimerTray()
            HandsFreeBar(handsFree: handsFree, reply: reply, hasTimer: !StepTimers.durations(in: recipe.steps[current]).isEmpty)
            buttons
        }
        .background(Color.cream)
        .sensoryFeedback(.selection, trigger: current)
        .sheet(isPresented: $showsIngredients) { ingredients }
        .onAppear {
            step = current
            UIApplication.shared.isIdleTimerDisabled = true
            handsFree.onCommand = perform
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            handsFree.turnOff()
        }
        .onChange(of: scenePhase) {
            switch scenePhase {
            case .background: handsFree.suspend()
            case .active: handsFree.resume()
            default: break
            }
        }
        .task(id: reply) {
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { reply = nil }
        }
    }

    private func perform(_ command: VoiceCommand) {
        switch command {
        case .next:
            showsIngredients = false
            if isLast { reply = "That was the last step. Tap Done to finish." } else { advance() }
        case .back:
            if showsIngredients { showsIngredients = false } else if current > 0 { move(to: current - 1) }
        case .step(let number):
            showsIngredients = false
            if recipe.steps.indices.contains(number - 1) {
                move(to: number - 1)
            } else {
                reply = "This recipe has \(recipe.steps.count) steps."
            }
        case .showIngredients: showsIngredients = true
        case .hideIngredients: showsIngredients = false
        case .startTimer(let duration): startTimer(duration)
        }
    }

    /// Starts a timer for the length said, or for the only time in the step.
    private func startTimer(_ spoken: StepTimers.Duration?) {
        let written = StepTimers.durations(in: recipe.steps[current])
        guard let duration = spoken ?? (written.count == 1 ? written[0] : nil) else {
            reply = written.isEmpty ? "Say how long, like “start a 10 minute timer”." : "Say which one, like “start a \(written[0].label) timer”."
            return
        }
        Task {
            do throws(KitchenTimers.Problem) {
                try await timers.start(duration, for: recipe.title)
                reply = "Started a \(duration.label) timer."
            } catch {
                reply = error == .notAllowed
                    ? "Turn on Alarms for Wait Family in Settings to use timers." : "Couldn’t start the timer. Please try again."
            }
        }
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            Button("Close cook mode", systemImage: "xmark") { dismiss() }
                .labelStyle(CircleIconStyle())
            VStack(spacing: 2) {
                Text(recipe.title)
                    .textStyle(.label)
                    .foregroundStyle(Color.ink)
                    .lineLimit(1)
                HStack(spacing: 4) {
                    Image(systemName: "sun.max").imageScale(.small)
                    Text("Screen stays on")
                }
                .textStyle(.caption)
                .foregroundStyle(Color.sage)
                .accessibilityElement(children: .combine)
            }
            .frame(maxWidth: .infinity)
            Button("Ingredients", systemImage: "list.bullet") { showsIngredients = true }
                .labelStyle(CircleIconStyle())
        }
        .padding(.horizontal, Metrics.gutter)
        .padding(.vertical, 10)
        // Like a navigation bar, this stops growing so the step keeps most of the screen.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private var progressBar: some View {
        HStack(spacing: 5) {
            ForEach(recipe.steps.indices, id: \.self) { index in
                Capsule().fill(index <= current ? Color.accent : .line)
            }
        }
        .frame(height: 5)
        .padding(.horizontal, Metrics.gutter)
        .accessibilityHidden(true)
    }

    private func page(_ index: Int, _ text: String) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Step \(index + 1) of \(recipe.steps.count)")
                    .eyebrow()
                    .accessibilityIdentifier("cook-step-\(index + 1)")
                EmphasizedText(step: text, style: .cookStep, emphasis: .cookStepBold)
                    .foregroundStyle(Color.ink)
                StepTimerButtons(step: text, recipeTitle: recipe.title)
                    .padding(.top, 6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Metrics.gutter)
            .padding(.vertical, 28)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private var buttons: some View {
        HStack(spacing: 12) {
            Button { move(to: current - 1) } label: {
                // "Back" and "Next" don't fit side by side in the largest text sizes.
                if textSize.isAccessibilitySize {
                    Label("Back", systemImage: "chevron.left").labelStyle(.iconOnly)
                } else {
                    Label("Back", systemImage: "chevron.left")
                }
            }
            .buttonStyle(SecondaryButtonStyle(fillsWidth: !textSize.isAccessibilitySize))
            .disabled(current == 0)
            if isLast {
                Button {
                    // Finished, so the recipe starts fresh next time.
                    progress.clear(recipe)
                    onFinish()
                    dismiss()
                } label: {
                    Label("Done", systemImage: "checkmark")
                }
                .buttonStyle(PrimaryButtonStyle(fillsWidth: true))
            } else {
                Button(action: advance) {
                    HStack(spacing: 8) {
                        Text("Next")
                        Image(systemName: "chevron.right").accessibilityHidden(true)
                    }
                }
                .buttonStyle(PrimaryButtonStyle(fillsWidth: true))
            }
        }
        .padding(.horizontal, Metrics.gutter)
        .padding(.vertical, 10)
    }

    private func advance() {
        progress.setChecked(true, current, in: .steps, of: recipe)
        move(to: current + 1)
    }

    private func move(to index: Int) {
        withAnimation { step = index }
    }

    private var ingredients: some View {
        NavigationStack {
            ScrollView {
                IngredientList(recipe: recipe, factor: session.factor)
                    .padding(.horizontal, Metrics.gutter)
                    .padding(.bottom, 20)
            }
            .background(Color.cream)
            .navigationTitle("Ingredients")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Close", systemImage: "xmark") { showsIngredients = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

private struct CircleIconStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        // Keeps the title for VoiceOver, which it loses when only the icon is used.
        Label(configuration)
            .labelStyle(.iconOnly)
            .fontWeight(.semibold)
            .foregroundStyle(Color.ink)
            .frame(width: Metrics.tapTarget, height: Metrics.tapTarget)
            .background(Color.linen, in: .circle)
    }
}
