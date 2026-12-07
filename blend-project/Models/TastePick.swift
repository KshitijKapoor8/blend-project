import Foundation

/// A nearby café scored for one person: everyone's category averages weighed by that person's
/// coffee preferences (Settings › Coffee preferences, or the default weights).
struct TastePick {
    let cafe: NearbyCafe
    let shopID: String
    /// 0...5, after pulling thinly rated cafés toward an average café.
    let fit: Double
    /// Category that contributes most to this person's fit, for "because you value …".
    let reasonKey: String?
    let ratingCount: Int
    let ratedByYou: Bool

    var matchPercent: Int { Int((fit / 5 * 100).rounded()) }
}

enum TastePicker {
    /// What an unknown café is assumed to score, and how many ratings that assumption is worth.
    /// One glowing review shouldn't outrank a café many people rate highly.
    static let priorScore = 3.5
    static let priorWeight = 2.0

    /// Best match first. Cafés you haven't rated come before ones you have, since a pick
    /// should be somewhere new; equal fits go to the closer café.
    static func rank(_ cafes: [NearbyCafe], shopID: (NearbyCafe) -> String,
                     summaries: [String: ShopSummary], weights: [String: Double],
                     ratedByYou: Set<String> = []) -> [TastePick] {
        var seen = Set<String>()
        let picks: [TastePick] = cafes.compactMap { cafe in
            let id = shopID(cafe)
            guard seen.insert(id).inserted, let summary = summaries[id], summary.count > 0 else { return nil }
            let averages = Dictionary(uniqueKeysWithValues: ShopSummary.categories.compactMap { key in
                summary.average(key).map { (key, $0) }
            })
            guard let raw = BlendScore.weightedAverage(ratings: averages, weights: weights) else { return nil }
            let n = Double(summary.count)
            let fit = (raw * n + priorScore * priorWeight) / (n + priorWeight)
            return TastePick(cafe: cafe, shopID: id, fit: fit,
                             reasonKey: reason(averages: averages, weights: weights),
                             ratingCount: summary.count, ratedByYou: ratedByYou.contains(id))
        }
        return picks.sorted {
            if $0.ratedByYou != $1.ratedByYou { return !$0.ratedByYou }
            if abs($0.fit - $1.fit) > 0.000001 { return $0.fit > $1.fit }
            return $0.cafe.distanceMeters < $1.cafe.distanceMeters
        }
    }

    /// The category you weigh most among those this café does well (4+ stars);
    /// failing that, the one adding most to your score.
    static func reason(averages: [String: Double], weights: [String: Double]) -> String? {
        func contribution(_ key: String) -> Double { (weights[key] ?? 0) * (averages[key] ?? 0) }
        let strong = BlendScore.categoryKeys.filter { (averages[$0] ?? 0) >= 4 }
        // Equal weights go to the category the café does best.
        if let key = strong.max(by: { ((weights[$0] ?? 0), contribution($0)) < ((weights[$1] ?? 0), contribution($1)) }) {
            return key
        }
        return BlendScore.categoryKeys.filter { averages[$0] != nil }.max { contribution($0) < contribution($1) }
    }
}
