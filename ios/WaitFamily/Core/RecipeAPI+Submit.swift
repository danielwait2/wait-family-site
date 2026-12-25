import Foundation

extension RecipeAPI {
    /// The site's reason for turning a recipe down, or why it couldn't be sent.
    struct SubmitFailure: LocalizedError, Equatable {
        let errorDescription: String?
    }

    private struct Submission: Encodable {
        let title, description: String
        let ingredients, steps: [String]
        let category: String
        let submittedBy: String?
        let prepTime, cookTime, serves: Int?
    }

    /// Sends a recipe to the family site, where it waits for an admin to approve it.
    func submit(_ draft: RecipeDraft, from name: String) async throws(SubmitFailure) {
        let recipe = draft.recipe(id: 0)
        let submission = Submission(
            title: recipe.title, description: recipe.description, ingredients: recipe.ingredients, steps: recipe.steps,
            category: recipe.category, submittedBy: name.trimmed.isEmpty ? nil : name.trimmed,
            prepTime: recipe.prepTime, cookTime: recipe.cookTime, serves: recipe.serves
        )
        var request = request("api/recipes")
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let data: Data
        let status: Int?
        do {
            request.httpBody = try JSONEncoder().encode(submission)
            (data, status) = try await send(request)
        } catch Failure.offline {
            throw SubmitFailure(errorDescription: "You’re offline. Keep it on your phone for now and send it later.")
        } catch {
            // The site would keep both copies, so don't invite a second try without checking.
            throw SubmitFailure(errorDescription: "The connection dropped, so the recipe may or may not have arrived. Check with an admin before sending it again.")
        }
        if status == 201 { return }
        let reason = status == 400 ? (try? JSONDecoder().decode([String: String].self, from: data))?["message"] : nil
        throw SubmitFailure(errorDescription: reason ?? "The recipe couldn’t be sent. Please try again later.")
    }
}
