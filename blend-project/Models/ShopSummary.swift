import Foundation

/// Running totals of everyone's ratings for one shop, stored at `shops/{shopId}`.
struct ShopSummary: Equatable {
    /// Same keys and order as the Rate screen.
    static let categories = ["product", "vibe", "service", "seating", "location"]
    static let categoryTitles = [
        "product": "Product quality", "vibe": "Vibe", "service": "Barista service",
        "seating": "Seating", "location": "Location"
    ]

    /// Number of ratings included.
    var count = 0
    /// Total stars per category.
    var sums: [String: Int] = [:]
    var counts: [String: Int] = [:]

    func average(_ category: String) -> Double? {
        guard let rated = counts[category], rated > 0 else { return nil }
        return Double(sums[category] ?? 0) / Double(rated)
    }

    /// Overall score: the mean of the category averages.
    var blendScore: Double? {
        let averages = Self.categories.compactMap(average)
        return averages.isEmpty ? nil : averages.reduce(0, +) / Double(averages.count)
    }

    /// How the totals change when one person's counted rating goes from `old` to `new` (nil = not counted).
    struct Change: Equatable {
        var count = 0
        var sums: [String: Int] = [:]
        var counts: [String: Int] = [:]

        var isEmpty: Bool {
            count == 0 && sums.values.allSatisfy { $0 == 0 } && counts.values.allSatisfy { $0 == 0 }
        }
    }

    static func change(from old: [String: Int]?, to new: [String: Int]?) -> Change {
        var change = Change(count: (new == nil ? 0 : 1) - (old == nil ? 0 : 1))
        for category in categories {
            let before = old?[category] ?? 0
            let after = new?[category] ?? 0
            change.sums[category] = after - before
            change.counts[category] = (after > 0 ? 1 : 0) - (before > 0 ? 1 : 0)
        }
        return change
    }

    func applying(_ change: Change) -> ShopSummary {
        var result = self
        result.count += change.count
        for category in Self.categories {
            result.sums[category, default: 0] += change.sums[category] ?? 0
            result.counts[category, default: 0] += change.counts[category] ?? 0
        }
        return result
    }

    /// Example: "Karnika, Pranav and Kshitij have been here"
    static func visitorsLine(_ names: [String]) -> [(text: String, bold: Bool)] {
        let first = names.map { $0.split(separator: " ").first.map(String.init) ?? $0 }
        guard !first.isEmpty else { return [] }
        var parts: [(text: String, bold: Bool)] = []
        let shown = first.count > 3 ? Array(first.prefix(2)) : first
        for (index, name) in shown.enumerated() {
            if index > 0 {
                parts.append((index == shown.count - 1 && first.count <= 3 ? " and " : ", ", false))
            }
            parts.append((name, true))
        }
        if first.count > 3 {
            parts.append((" and \(first.count - 2) others", false))
        }
        parts.append((first.count == 1 ? " has been here" : " have been here", false))
        return parts
    }
}
