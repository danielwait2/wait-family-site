import SwiftUI

/// A recipe's scaled ingredients, each with a box to check off.
struct IngredientList: View {
    let recipe: Recipe
    let factor: Double

    @Environment(CookProgress.self) private var progress
    @ScaledMetric(relativeTo: .body) private var boxSize: CGFloat = 26

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(recipe.ingredients.enumerated()), id: \.offset) { index, line in
                if RecipeFormat.isIngredientHeading(line) {
                    Text(line.trimmingCharacters(in: .whitespaces).dropLast())
                        .textStyle(.cardTitle)
                        .foregroundStyle(Color.ink)
                        .padding(.top, 18)
                        .padding(.bottom, 6)
                        .accessibilityAddTraits(.isHeader)
                } else {
                    row(index, IngredientScaler.scale(line, by: factor))
                }
            }
        }
        .sensoryFeedback(.selection, trigger: recipe.ingredients.indices.filter { isChecked($0) })
    }

    private func isChecked(_ index: Int) -> Bool { progress.isChecked(index, in: .ingredients, of: recipe) }

    private func row(_ index: Int, _ line: IngredientScaler.Line) -> some View {
        let isChecked = isChecked(index)
        return Button { progress.toggle(index, in: .ingredients, of: recipe) } label: {
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 7)
                    .fill(isChecked ? Color.sage : .paper)
                    .strokeBorder(isChecked ? Color.sage : .lineStrong, lineWidth: 1.5)
                    .frame(width: boxSize, height: boxSize)
                    .overlay {
                        if isChecked {
                            Image(systemName: "checkmark").font(.footnote.weight(.bold)).foregroundStyle(.white)
                        }
                    }
                EmphasizedText(ingredient: line)
                    .strikethrough(isChecked)
                    .foregroundStyle(isChecked ? Color.inkFaint : .ink)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 11)
            .contentShape(.rect)
            .overlay(alignment: .bottom) { Color.line.frame(height: 1) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(line.text)
        .accessibilityValue(isChecked ? "Checked" : "Not checked")
        .accessibilityIdentifier("ingredient")
    }
}
