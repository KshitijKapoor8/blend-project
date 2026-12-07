import Foundation
import CoreLocation

struct BlendCafeRating {
    let shopID: String
    let shopName: String
    let categories: [String: Double]
    var coordinate: BlendCoordinate? = nil
}

struct BlendSpot {
    let shopID: String
    let shopName: String
    let yourScore: Double
    let friendScore: Double
    let yourScoreEstimated: Bool
    let friendScoreEstimated: Bool
    var yourDistanceMiles: Double? = nil
    var friendDistanceMiles: Double? = nil

    // Equal weight for the two people; category weights are applied first.
    var jointScore: Double { (yourScore + friendScore) / 2 }
}

struct FriendBlend {
    let matchPercent: Int?
    let sharedCafeCount: Int
    let spots: [BlendSpot]
    var yourCustomPriorities = false
    var friendCustomPriorities = false

    /// The viewer sees shared cafés and cafés rated only by their friend.
    var recommendationsForYou: [BlendSpot] { spots.filter { !$0.friendScoreEstimated } }

    static func build(yours: [BlendCafeRating], friends: [BlendCafeRating],
                      yourLocation: BlendCoordinate? = nil, friendLocation: BlendCoordinate? = nil,
                      yourWeights: [String: Double] = BlendScore.defaultWeights,
                      friendWeights: [String: Double] = BlendScore.defaultWeights) -> FriendBlend {
        func normalized(_ weights: [String: Double]) -> [String: Double] {
            guard BlendScore.categoryKeys.allSatisfy({ weights[$0].map { $0.isFinite && $0 >= 0 } == true }),
                  let scale = BlendScore.categoryKeys.compactMap({ weights[$0] }).max(), scale > 0 else { return BlendScore.defaultWeights }
            let scaled = Dictionary(uniqueKeysWithValues: BlendScore.categoryKeys.map { ($0, (weights[$0] ?? 0) / scale) })
            let sum = BlendScore.categoryKeys.reduce(0.0) { $0 + (scaled[$1] ?? 0) }
            return scaled.mapValues { $0 / sum }
        }
        let ownWeights = normalized(yourWeights)
        let otherWeights = normalized(friendWeights)
        let agreementWeights = Dictionary(uniqueKeysWithValues: BlendScore.categoryKeys.map {
            ($0, ((ownWeights[$0] ?? 0) + (otherWeights[$0] ?? 0)) / 2)
        })
        func valid(_ ratings: [BlendCafeRating]) -> [String: BlendCafeRating] {
            var result: [String: BlendCafeRating] = [:]
            for rating in ratings where !rating.shopID.isEmpty {
                let categories = rating.categories.filter {
                    BlendScore.categoryKeys.contains($0.key) && $0.value.isFinite && $0.value > 0 && $0.value <= 5
                }
                guard !categories.isEmpty else { continue }
                result[rating.shopID] = BlendCafeRating(shopID: rating.shopID, shopName: rating.shopName, categories: categories, coordinate: rating.coordinate)
            }
            return result
        }
        let you = valid(yours)
        let friend = valid(friends)
        let shared = Set(you.keys).intersection(friend.keys).sorted()
        var agreements: [Double] = []
        for id in shared {
            guard let a = you[id], let b = friend[id] else { continue }
            var differences: [String: Double] = [:]
            for category in BlendScore.categoryKeys {
                if let first = a.categories[category], let second = b.categories[category] {
                    differences[category] = abs(first - second)
                }
            }
            if let difference = BlendScore.weightedAverage(ratings: differences, weights: agreementWeights) {
                agreements.append(1 - difference / 5)
            }
        }
        let percent = agreements.isEmpty ? nil :
            Int((100 * agreements.reduce(0, +) / Double(agreements.count)).rounded())

        func means(_ ratings: [String: BlendCafeRating]) -> [String: Double] {
            var result: [String: Double] = [:]
            for category in BlendScore.categoryKeys {
                let values = ratings.values.compactMap { $0.categories[category] }
                if !values.isEmpty { result[category] = values.reduce(0, +) / Double(values.count) }
            }
            return result
        }
        let yourMeans = means(you)
        let friendMeans = means(friend)
        // With sufficient history, adjust the observed café scores by
        // the difference in each person's usual category ratings. Never use cosine.
        func estimate(_ observed: BlendCafeRating, target: [String: Double],
                      source: [String: Double], weights: [String: Double]) -> Double? {
            var adjusted: [String: Double] = [:]
            for category in BlendScore.categoryKeys {
                if let score = observed.categories[category] {
                    let adjustment: Double
                    if let targetMean = target[category], let sourceMean = source[category] {
                        adjustment = targetMean - sourceMean
                    } else {
                        adjustment = 0
                    }
                    adjusted[category] = min(5, max(0, score + adjustment))
                }
            }
            return BlendScore.weightedAverage(ratings: adjusted, weights: weights)
        }

        var spots: [BlendSpot] = []
        for id in Set(you.keys).union(friend.keys).sorted() {
            let a = you[id]
            let b = friend[id]
            let ownActual = a.flatMap { BlendScore.weightedAverage(ratings: $0.categories, weights: ownWeights) }
            let friendActual = b.flatMap { BlendScore.weightedAverage(ratings: $0.categories, weights: otherWeights) }
            var ownScore = ownActual
            var otherScore = friendActual
            // A new visitor can still get a category-based fit using their stated priorities.
            // History calibration is optional; an estimate never becomes an actual review.
            if ownScore == nil, let b {
                ownScore = you.count >= 3 && friend.count >= 3
                    ? estimate(b, target: yourMeans, source: friendMeans, weights: ownWeights)
                    : nil
                ownScore = ownScore ?? BlendScore.weightedAverage(ratings: b.categories, weights: ownWeights)
            }
            if otherScore == nil, let a {
                otherScore = you.count >= 3 && friend.count >= 3
                    ? estimate(a, target: friendMeans, source: yourMeans, weights: otherWeights)
                    : nil
                otherScore = otherScore ?? BlendScore.weightedAverage(ratings: a.categories, weights: otherWeights)
            }
            guard let ownScore, let otherScore else { continue }
            let coordinate = a?.coordinate ?? b?.coordinate
            spots.append(BlendSpot(shopID: id, shopName: a?.shopName ?? b?.shopName ?? "Coffee shop",
                                   yourScore: ownScore, friendScore: otherScore,
                                   yourScoreEstimated: ownActual == nil, friendScoreEstimated: friendActual == nil,
                                   yourDistanceMiles: coordinate.flatMap { yourLocation?.distanceMiles(to: $0) },
                                   friendDistanceMiles: coordinate.flatMap { friendLocation?.distanceMiles(to: $0) }))
        }
        spots.sort {
            if abs($0.jointScore - $1.jointScore) > 0.000001 { return $0.jointScore > $1.jointScore }
            return $0.shopID < $1.shopID
        }
        return FriendBlend(matchPercent: percent, sharedCafeCount: agreements.count, spots: spots)
    }
}

/// Validated coordinates used only for local, straight-line distance calculations.
struct BlendCoordinate: Equatable {
    let latitude: Double
    let longitude: Double

    init?(latitude: Double?, longitude: Double?) {
        guard let latitude, let longitude, latitude.isFinite, longitude.isFinite,
              (-90...90).contains(latitude), (-180...180).contains(longitude) else { return nil }
        self.latitude = latitude
        self.longitude = longitude
    }

    func distanceMiles(to other: BlendCoordinate) -> Double {
        CLLocation(latitude: latitude, longitude: longitude)
            .distance(from: CLLocation(latitude: other.latitude, longitude: other.longitude)) / 1609.344
    }

    static func savedDiscoverLocation(defaults: UserDefaults = .standard) -> BlendCoordinate? {
        let area = defaults.dictionary(forKey: "discoverSearchArea")
        return BlendCoordinate(latitude: area?["latitude"] as? Double, longitude: area?["longitude"] as? Double)
    }

    /// Nearby participation is optional. Don't reuse old or implausibly future-dated shared locations.
    static func recentShared(latitude: Double?, longitude: Double?, updatedAt: Date?, now: Date = Date()) -> BlendCoordinate? {
        guard let updatedAt, now.timeIntervalSince(updatedAt) <= 24 * 60 * 60,
              updatedAt.timeIntervalSince(now) <= 5 * 60 else { return nil }
        return BlendCoordinate(latitude: latitude, longitude: longitude)
    }
}
