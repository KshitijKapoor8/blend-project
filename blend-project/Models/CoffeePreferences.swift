import Foundation

/// Percentage shares for Blend fit, separate from café review stars.
struct CoffeePreferences: Equatable {
    let percentages: [String: Int]
    private let legacyWeights: [String: Double]?
    var isLegacy: Bool { legacyWeights != nil }

    init?(percentages: [String: Int]) {
        guard Set(percentages.keys) == Set(BlendScore.categoryKeys),
              percentages.values.allSatisfy({ (5...80).contains($0) && $0 % 5 == 0 }),
              percentages.values.reduce(0, +) == 100 else { return nil }
        self.percentages = percentages
        legacyWeights = nil
    }

    /// Older 1–5 surveys keep their exact scoring until the user edits and saves them.
    init?(importance: [String: Int]) {
        guard Set(importance.keys) == Set(BlendScore.categoryKeys),
              importance.values.allSatisfy({ (1...5).contains($0) }) else { return nil }
        let sum = Double(importance.values.reduce(0, +))
        legacyWeights = importance.mapValues { Double($0) / sum }
        percentages = Self.allocate(keys: BlendScore.categoryKeys, totalUnits: 20, weights: importance.mapValues(Double.init))
            .mapValues { $0 * 5 }
    }

    var weights: [String: Double] { legacyWeights ?? percentages.mapValues { Double($0) / 100 } }

    func adjusting(_ key: String, to value: Int) -> CoffeePreferences {
        guard BlendScore.categoryKeys.contains(key) else { return self }
        let target = min(80, max(5, Int((Double(value) / 5).rounded()) * 5))
        let others = BlendScore.categoryKeys.filter { $0 != key }
        var result = Self.allocate(keys: others, totalUnits: (100 - target) / 5,
                                   weights: percentages.mapValues(Double.init)).mapValues { $0 * 5 }
        result[key] = target
        return CoffeePreferences(percentages: result) ?? self
    }

    /// Allocate whole 5% units proportionally, keeping at least one unit per category.
    private static func allocate(keys: [String], totalUnits: Int, weights: [String: Double]) -> [String: Int] {
        // Every category needs its one unit, so there must be at least one unit per key.
        guard let firstKey = keys.first, totalUnits >= keys.count else {
            return Dictionary(uniqueKeysWithValues: keys.map { ($0, 1) })
        }
        let sum = keys.reduce(0.0) { $0 + (weights[$1] ?? 0) }
        // All-zero weights would divide by zero; share the units evenly instead.
        let share: (String) -> Double = { key in
            sum > 0 ? (weights[key] ?? 0) / sum : 1 / Double(keys.count)
        }
        let desired = Dictionary(uniqueKeysWithValues: keys.map { ($0, share($0) * Double(totalUnits)) })
        var result = Dictionary(uniqueKeysWithValues: keys.map { ($0, 1) })
        for _ in keys.count..<totalUnits {
            // Stable category order breaks equal rounding remainders consistently.
            var next = firstKey
            for key in keys.dropFirst() {
                let candidateDeficit = (desired[key] ?? 0) - Double(result[key] ?? 0)
                let currentDeficit = (desired[next] ?? 0) - Double(result[next] ?? 0)
                if candidateDeficit > currentDeficit + 0.000001 { next = key }
            }
            result[next, default: 0] += 1
        }
        return result
    }

    static let initial = CoffeePreferences(percentages: ["product": 40, "vibe": 25, "service": 15, "seating": 10, "location": 10])!
    static let titles = ["product": "Coffee & drinks", "vibe": "Atmosphere", "service": "Service", "seating": "Seating", "location": "Location"]
}
