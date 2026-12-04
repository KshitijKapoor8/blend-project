import Foundation

/// A person's average stars per category, worked out from their ratings.
enum TasteProfile {
    static let categories: [(key: String, name: String)] = [
        ("vibe", "Vibe"), ("product", "Product quality"), ("service", "Barista service"),
        ("seating", "Seating"), ("location", "Location")
    ]

    /// Zero stars means the category wasn't rated, so it is skipped. Nil means no ratings to average.
    static func average(of category: String, in ratings: [[String: Int]]) -> Double? {
        let stars = ratings.compactMap { $0[category] }.filter { (1...5).contains($0) }
        guard !stars.isEmpty else { return nil }
        return Double(stars.reduce(0, +)) / Double(stars.count)
    }
}
