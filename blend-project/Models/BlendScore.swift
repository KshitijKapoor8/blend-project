import Foundation

/// A category-weighted score on the original 0...5 rating scale.
enum BlendScore {
    static let categoryKeys = ["product", "vibe", "service", "seating", "location"]

    // Starting product priorities; callers can supply a different set of weights.
    static let defaultWeights: [String: Double] = [
        "product": 0.40,
        "vibe": 0.25,
        "service": 0.15,
        "seating": 0.10,
        "location": 0.10
    ]

    /// Normalizes positive weights across categories with available ratings.
    /// Missing categories are excluded; an explicit zero is a valid rating.
    /// Invalid input and a zero total weight produce no score.
    static func weightedAverage(
        ratings: [String: Double],
        weights: [String: Double] = defaultWeights
    ) -> Double? {
        let categories = categoryKeys.filter { ratings[$0] != nil }
        guard !categories.isEmpty else { return nil }
        for key in categories {
            guard let rating = ratings[key], rating.isFinite, (0...5).contains(rating),
                  let weight = weights[key], weight.isFinite, weight >= 0 else { return nil }
        }

        // Scale before summing so large, finite weights cannot overflow.
        let scale = categories.compactMap { weights[$0] }.max() ?? 0
        guard scale > 0 else { return nil }
        var numerator = 0.0
        var denominator = 0.0
        for key in categories {
            guard let rating = ratings[key], let weight = weights[key] else { return nil }
            let normalizedWeight = weight / scale
            numerator += rating * normalizedWeight
            denominator += normalizedWeight
        }
        return numerator / denominator
    }
}
