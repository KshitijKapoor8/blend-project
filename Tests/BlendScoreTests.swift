import Foundation

@main
struct BlendScoreTests {
    static func main() {
        func check(_ actual: Double?, _ expected: Double, _ message: String) {
            guard let actual else { fatalError(message + ": missing score") }
            precondition(abs(actual - expected) < 0.000001, message)
        }

        let ratings: [String: Double] = [
            "product": 5, "vibe": 4, "service": 3, "seating": 2, "location": 1
        ]
        check(BlendScore.weightedAverage(ratings: ratings), 3.75, "Default weighted score")
        check(BlendScore.weightedAverage(ratings: ratings,
              weights: Dictionary(uniqueKeysWithValues: BlendScore.categoryKeys.map { ($0, 1.0) })),
              3, "Equal weights give the arithmetic mean")
        check(BlendScore.weightedAverage(ratings: ratings,
              weights: ["product": 40, "vibe": 25, "service": 15, "seating": 10, "location": 10]),
              3.75, "Weight scale does not affect score")
        check(BlendScore.weightedAverage(ratings: ["product": 5, "vibe": 1]),
              2.25 / 0.65, "Missing categories are renormalized")
        check(BlendScore.weightedAverage(ratings: ["product": 0]), 0, "Explicit zero remains valid")
        check(BlendScore.weightedAverage(ratings: ["product": 5, "vibe": 1],
              weights: ["product": 0, "vibe": 1]), 1, "Zero weight excludes a category")
        check(BlendScore.weightedAverage(ratings: ["product": 5, "vibe": 1],
              weights: ["product": Double.greatestFiniteMagnitude, "vibe": Double.greatestFiniteMagnitude]),
              3, "Large weights do not overflow")
        precondition(BlendScore.weightedAverage(ratings: [:]) == nil)
        precondition(BlendScore.weightedAverage(ratings: ["product": 5], weights: ["product": 0]) == nil)
        precondition(BlendScore.weightedAverage(ratings: ["product": 5], weights: [:]) == nil)
        for invalid in [-1.0, 6, Double.nan, Double.infinity] {
            precondition(BlendScore.weightedAverage(ratings: ["product": invalid]) == nil)
        }
        for invalid in [-1.0, Double.nan, Double.infinity] {
            precondition(BlendScore.weightedAverage(ratings: ["product": 5], weights: ["product": invalid]) == nil)
        }
        // Unlike cosine similarity, absolute rating values affect the score.
        check(BlendScore.weightedAverage(ratings: ["product": 1, "vibe": 1]), 1, "Low ratings")
        check(BlendScore.weightedAverage(ratings: ["product": 5, "vibe": 5]), 5, "High ratings")
        print("All BlendScore checks passed.")
    }
}
