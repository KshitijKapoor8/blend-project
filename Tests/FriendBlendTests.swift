import Foundation

@main
struct FriendBlendTests {
    static func main() {
        func rating(_ id: String, _ value: Double) -> BlendCafeRating {
            BlendCafeRating(shopID: id, shopName: id, categories: ["product": value, "vibe": value])
        }
        let empty = FriendBlend.build(yours: [], friends: [])
        precondition(empty.matchPercent == nil && empty.spots.isEmpty)
        let identical = FriendBlend.build(yours: [rating("a", 5)], friends: [rating("a", 5)])
        precondition(identical.matchPercent == 100 && identical.sharedCafeCount == 1)
        precondition(identical.spots[0].jointScore == 5)
        let opposite = FriendBlend.build(yours: [rating("a", 1)], friends: [rating("a", 5)])
        precondition(opposite.matchPercent == 20 && opposite.spots[0].jointScore == 3)
        let blanks = FriendBlend.build(yours: [rating("a", 0)], friends: [rating("a", 5)])
        precondition(blanks.matchPercent == nil && blanks.spots.first?.yourScoreEstimated == true, "Blank categories are not zero-star preferences")
        let partial = ["product": 5.0, "vibe": 0, "service": 0, "seating": 0, "location": 0]
        let partialBlend = FriendBlend.build(
            yours: [BlendCafeRating(shopID: "a", shopName: "A", categories: partial)],
            friends: [BlendCafeRating(shopID: "a", shopName: "A", categories: ["product": 5])])
        precondition(partialBlend.matchPercent == 100 && partialBlend.spots[0].yourScore == BlendScore.starAverage(ratings: partial),
                     "Blend scores use the same blank-category semantics as personal and community scores")
        let incomparable = FriendBlend.build(
            yours: [BlendCafeRating(shopID: "a", shopName: "A", categories: ["product": 5, "vibe": 0])],
            friends: [BlendCafeRating(shopID: "a", shopName: "A", categories: ["product": 0, "vibe": 5])])
        precondition(incomparable.matchPercent == nil, "No compatibility inferred from shared blanks")
        let noShared = FriendBlend.build(yours: [rating("a", 4)], friends: [rating("b", 5)])
        precondition(noShared.matchPercent == nil && noShared.spots.count == 2)
        let newVisitor = FriendBlend.build(yours: [], friends: [BlendCafeRating(shopID: "new", shopName: "New", categories: ["product": 5, "vibe": 1, "service": 4, "seating": 2, "location": 3])],
            yourWeights: ["product": 0.1, "vibe": 0.6, "service": 0.1, "seating": 0.1, "location": 0.1])
        precondition(newVisitor.matchPercent == nil && newVisitor.sharedCafeCount == 0)
        precondition(newVisitor.spots.count == 1 && newVisitor.spots[0].yourScoreEstimated && !newVisitor.spots[0].friendScoreEstimated)
        precondition(abs(newVisitor.spots[0].yourScore - 2.0) < 0.000001, "Unseen fit uses all five category ratings with the new visitor's weights")
        let noVisits = FriendBlend.build(yours: [], friends: [])
        precondition(noVisits.spots.isEmpty, "Never invent a café neither person rated")
        let coldSwap = FriendBlend.build(yours: [rating("a", 4)], friends: [rating("b", 5)])
        let swappedCold = FriendBlend.build(yours: [rating("b", 5)], friends: [rating("a", 4)])
        precondition(coldSwap.spots.map(\.shopID) == swappedCold.spots.map(\.shopID))
        let weighted = FriendBlend.build(
            yours: [BlendCafeRating(shopID: "w", shopName: "Weighted", categories: ["product": 5, "vibe": 1])],
            friends: [BlendCafeRating(shopID: "w", shopName: "Weighted", categories: ["product": 1, "vibe": 5])]
        )
        precondition(abs(weighted.spots[0].yourScore - 2.25 / 0.65) < 0.000001)
        precondition(weighted.matchPercent == 20)
        let yours = [rating("a", 5), rating("b", 4), rating("c", 3)]
        let theirs = [rating("a", 4), rating("b", 3), rating("d", 2)]
        let result = FriendBlend.build(yours: yours, friends: theirs)
        precondition(result.spots.count == 4 && result.sharedCafeCount == 2)
        precondition(result.spots.first?.shopID == "a")
        precondition(result.spots.first { $0.shopID == "d" }?.yourScoreEstimated == true)
        precondition(result.spots.first { $0.shopID == "c" }?.friendScoreEstimated == true)
        precondition(result.spots.allSatisfy { (0...5).contains($0.yourScore) && (0...5).contains($0.friendScore) })
        precondition(result.recommendationsForYou.contains { $0.shopID == "a" })
        precondition(result.recommendationsForYou.contains { $0.shopID == "d" && $0.yourScoreEstimated })
        precondition(!result.recommendationsForYou.contains { $0.shopID == "c" }, "Never label a viewer-only café as new to the viewer")
        precondition(newVisitor.recommendationsForYou.count == 1)
        precondition(FriendBlend.build(yours: [rating("only-you", 5)], friends: []).recommendationsForYou.isEmpty)
        let swapped = FriendBlend.build(yours: theirs, friends: yours)
        precondition(result.matchPercent == swapped.matchPercent)
        precondition(result.spots.map(\.shopID) == swapped.spots.map(\.shopID))
        let invalid = FriendBlend.build(yours: [rating("a", .nan)], friends: [rating("a", 4)])
        precondition(invalid.matchPercent == nil && invalid.spots.first?.yourScoreEstimated == true)
        precondition(FeedComment.validatedText(" \n ") == nil)
        precondition(FeedComment.validatedText(" Hello \n") == "Hello")
        precondition(FeedComment.validatedText(String(repeating: "a", count: 501)) == nil)
        precondition(FeedComment.validatedText(String(repeating: "😀", count: 250)) != nil)
        precondition(FeedComment.validatedText(String(repeating: "😀", count: 251)) == nil)
        let origin = BlendCoordinate(latitude: 30, longitude: -97)!
        let north = BlendCoordinate(latitude: 31, longitude: -97)!
        precondition(origin.distanceMiles(to: origin) == 0)
        precondition((68...70).contains(origin.distanceMiles(to: north)), "Distances are converted from meters to miles")
        precondition(BlendCoordinate(latitude: 91, longitude: -97) == nil)
        precondition(BlendCoordinate(latitude: .nan, longitude: -97) == nil)
        let now = Date()
        precondition(BlendCoordinate.recentShared(latitude: 30, longitude: -97, updatedAt: now, now: now) != nil)
        precondition(BlendCoordinate.recentShared(latitude: 30, longitude: -97, updatedAt: now.addingTimeInterval(-86401), now: now) == nil)
        precondition(BlendCoordinate.recentShared(latitude: 30, longitude: -97, updatedAt: now.addingTimeInterval(301), now: now) == nil)
        let located = BlendCafeRating(shopID: "local", shopName: "Local", categories: ["product": 5], coordinate: origin)
        let distances = FriendBlend.build(yours: [located], friends: [located], yourLocation: origin, friendLocation: north)
        precondition(distances.spots[0].yourDistanceMiles == 0)
        precondition((68...70).contains(distances.spots[0].friendDistanceMiles!))
        precondition(distances.spots[0].jointScore == 5, "Distance does not change taste ranking")
        let missing = FriendBlend.build(yours: [located], friends: [located])
        precondition(missing.spots[0].yourDistanceMiles == nil && missing.spots[0].friendDistanceMiles == nil)
        let coffeeFirst = CoffeePreferences(importance: ["product": 4, "vibe": 1, "service": 3, "seating": 3, "location": 3])!
        let vibeFirst = CoffeePreferences(importance: ["product": 1, "vibe": 4, "service": 3, "seating": 3, "location": 3])!
        precondition(abs(coffeeFirst.weights.values.reduce(0, +) - 1) < 0.000001)
        precondition(CoffeePreferences(importance: ["product": 4]) == nil)
        precondition(CoffeePreferences(importance: ["product": 0, "vibe": 1, "service": 3, "seating": 3, "location": 3]) == nil)
        let evaluated = BlendCafeRating(shopID: "survey", shopName: "Survey", categories: ["product": 5, "vibe": 2])
        let personalized = FriendBlend.build(yours: [evaluated], friends: [evaluated], yourWeights: coffeeFirst.weights, friendWeights: vibeFirst.weights)
        precondition(abs(personalized.spots[0].yourScore - 4.4) < 0.000001)
        precondition(abs(personalized.spots[0].friendScore - 2.6) < 0.000001)
        precondition(abs(personalized.spots[0].jointScore - 3.5) < 0.000001)
        precondition(personalized.matchPercent == 100, "Same observations can agree while personal fit differs")
        let reversed = FriendBlend.build(yours: [evaluated], friends: [evaluated], yourWeights: vibeFirst.weights, friendWeights: coffeeFirst.weights)
        precondition(abs(reversed.spots[0].jointScore - personalized.spots[0].jointScore) < 0.000001)
        let coffee = BlendCafeRating(shopID: "coffee", shopName: "Coffee", categories: ["product": 5, "vibe": 1])
        let atmosphere = BlendCafeRating(shopID: "atmosphere", shopName: "Atmosphere", categories: ["product": 2, "vibe": 5])
        let newCoffee = FriendBlend.build(yours: [], friends: [coffee, atmosphere], yourWeights: coffeeFirst.weights)
        let newVibe = FriendBlend.build(yours: [], friends: [coffee, atmosphere], yourWeights: vibeFirst.weights)
        precondition(newCoffee.recommendationsForYou.first?.shopID == "coffee")
        precondition(newVibe.recommendationsForYou.first?.shopID == "atmosphere", "New-to-you suggestions respond to your own priorities without prior visits")
        let newPartial = FriendBlend.build(yours: [], friends: [BlendCafeRating(shopID: "partial", shopName: "Partial", categories: partial)])
        precondition(newPartial.recommendationsForYou[0].yourScore == 5, "Blank categories never lower an unseen café's fit")
        let preferCoffee = FriendBlend.build(yours: [coffee, atmosphere], friends: [coffee, atmosphere], yourWeights: coffeeFirst.weights, friendWeights: coffeeFirst.weights)
        let preferVibe = FriendBlend.build(yours: [coffee, atmosphere], friends: [coffee, atmosphere], yourWeights: vibeFirst.weights, friendWeights: vibeFirst.weights)
        precondition(preferCoffee.spots.first?.shopID == "coffee")
        precondition(preferVibe.spots.first?.shopID == "atmosphere", "Survey answers can change recommendation order")
        precondition(abs(BlendScore.starAverage(ratings: evaluated.categories)! - 2.5 / 0.65) < 0.000001, "Review scoring is independent of survey priorities")
        let targetHistory = ["a", "b", "c"].map { BlendCafeRating(shopID: $0, shopName: $0, categories: ["product": 5, "vibe": 1]) }
        let sourceHistory = [BlendCafeRating(shopID: "a", shopName: "a", categories: ["product": 3, "vibe": 3]),
                             BlendCafeRating(shopID: "b", shopName: "b", categories: ["product": 3, "vibe": 3]),
                             BlendCafeRating(shopID: "d", shopName: "d", categories: ["product": 5, "vibe": 1])]
        let predictedCoffee = FriendBlend.build(yours: targetHistory, friends: sourceHistory, yourWeights: coffeeFirst.weights)
        let predictedVibe = FriendBlend.build(yours: targetHistory, friends: sourceHistory, yourWeights: vibeFirst.weights)
        precondition(abs(predictedCoffee.spots.first { $0.shopID == "d" }!.yourScore - 4) < 0.000001)
        precondition(abs(predictedVibe.spots.first { $0.shopID == "d" }!.yourScore - 1) < 0.000001)
        precondition(predictedVibe.spots.first { $0.shopID == "d" }!.yourScoreEstimated)
        var mix = CoffeePreferences.initial
        precondition(mix.percentages.values.reduce(0, +) == 100)
        precondition(mix.percentages["product"] == 40)
        for key in BlendScore.categoryKeys {
            for value in stride(from: 5, through: 80, by: 5) {
                mix = mix.adjusting(key, to: value)
                precondition(mix.percentages[key] == value)
                precondition(mix.percentages.values.reduce(0, +) == 100)
                precondition(mix.percentages.values.allSatisfy { (5...80).contains($0) && $0 % 5 == 0 })
                precondition(abs(mix.weights.values.reduce(0, +) - 1) < 0.000001)
            }
        }
        precondition(CoffeePreferences(percentages: ["product": 41, "vibe": 24, "service": 15, "seating": 10, "location": 10]) == nil)
        precondition(CoffeePreferences(percentages: ["product": 40, "vibe": 20, "service": 15, "seating": 10, "location": 10]) == nil)
        precondition(coffeeFirst.isLegacy && abs(coffeeFirst.weights["product"]! - 4.0/14) < 0.000001)
        precondition(coffeeFirst.percentages.values.reduce(0, +) == 100)
        precondition(coffeeFirst.percentages.values.allSatisfy { $0 % 5 == 0 })
        print("Friend Blend, percentage steps, survey, distance, and comment validation checks passed.")
    }
}
