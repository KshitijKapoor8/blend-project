import Foundation

extension ShopSummary {
    /// Overall score, using the same category weights as a single rating.
    var weightedScore: Double? {
        let averages = Dictionary(uniqueKeysWithValues: Self.categories.compactMap { key in
            average(key).map { (key, $0) }
        })
        return BlendScore.weightedAverage(ratings: averages)
    }

    func adding(_ other: ShopSummary) -> ShopSummary {
        applying(Change(count: other.count, sums: other.sums, counts: other.counts))
    }

    /// All five categories as whole stars, with 0 for any left blank. Nil if a value is out of range.
    static func normalized(_ stars: [String: Int]) -> [String: Int]? {
        let complete = Dictionary(uniqueKeysWithValues: categories.map { ($0, stars[$0] ?? 0) })
        return complete.values.allSatisfy { (0...5).contains($0) } ? complete : nil
    }
}
