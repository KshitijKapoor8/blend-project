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

    /// Star controls use zero for a blank category. Exclude blanks from café scores.
    static func starAverage(ratings: [String: Double]) -> Double? {
        let known = ratings.filter { categoryKeys.contains($0.key) }
        guard known.values.allSatisfy({ $0.isFinite && (0...5).contains($0) }) else { return nil }
        return weightedAverage(ratings: known.filter { $0.value > 0 })
    }

    /// Recalculate older saved scores for display without rewriting their Firestore documents.
    /// Ratings without category data retain their stored overall score.
    static func savedRatingScore(_ data: [String: Any]) -> Double? {
        if let stars = data["ratings"] as? [String: Int],
           categoryKeys.contains(where: { stars[$0] != nil }),
           stars.filter({ categoryKeys.contains($0.key) }).values.allSatisfy({ (0...5).contains($0) }) {
            return starAverage(ratings: stars.mapValues(Double.init)) ?? 0
        }
        guard let stored = (data["score"] as? NSNumber)?.doubleValue,
              stored.isFinite, (0...5).contains(stored) else { return nil }
        return stored
    }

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
