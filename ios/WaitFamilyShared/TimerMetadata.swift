import AlarmKit

/// What a timer's countdown shows on the lock screen. Shared by the app and its widget extension.
struct TimerMetadata: AlarmMetadata {
    let recipeTitle: String
    let label: String
}
