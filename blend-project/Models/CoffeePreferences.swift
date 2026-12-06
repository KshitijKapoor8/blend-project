import Foundation

/// Stated category importance, separate from a café's review stars.
struct CoffeePreferences: Equatable {
    let importance: [String: Int]

    init?(importance: [String: Int]) {
        guard Set(importance.keys) == Set(BlendScore.categoryKeys),
              importance.values.allSatisfy({ (1...5).contains($0) }) else { return nil }
        self.importance = importance
    }

    var weights: [String: Double] {
        let total = Double(importance.values.reduce(0, +))
        return importance.mapValues { Double($0) / total }
    }

    static let initial = CoffeePreferences(importance: Dictionary(uniqueKeysWithValues: BlendScore.categoryKeys.map { ($0, 3) }))!
    static let titles = ["product": "Coffee & drinks", "vibe": "Atmosphere", "service": "Service", "seating": "Seating", "location": "Location"]
}
