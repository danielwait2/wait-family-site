import Foundation

/// How much of a recipe to make: by servings when the recipe says how many it serves, otherwise by batch.
struct ServingScale: Hashable, Codable, Sendable {
    let baseServings: Int?
    private(set) var servings: Int
    private(set) var batches: Double = 1

    init(baseServings: Int?) {
        self.baseServings = baseServings
        servings = baseServings ?? 1
    }

    var factor: Double {
        guard let baseServings else { return batches }
        return Double(servings) / Double(baseServings)
    }

    var isAdjusted: Bool { factor != 1 }

    var canDecrease: Bool { baseServings == nil ? batches > 0.5 : servings > 1 }

    var label: String {
        guard baseServings != nil else { return "\(batches.formatted())× batch" }
        return servings == 1 ? "1 serving" : "\(servings) servings"
    }

    mutating func increase() {
        if baseServings == nil { batches += 0.5 } else { servings += 1 }
    }

    mutating func decrease() {
        guard canDecrease else { return }
        if baseServings == nil { batches -= 0.5 } else { servings -= 1 }
    }

    /// The same number of servings after the recipe changes how many it serves.
    func rebased(on newBase: Int?) -> ServingScale {
        guard newBase != baseServings else { return self }
        var scale = ServingScale(baseServings: newBase)
        if newBase != nil, baseServings != nil { scale.servings = servings }
        return scale
    }

    mutating func reset() { self = ServingScale(baseServings: baseServings) }
}
