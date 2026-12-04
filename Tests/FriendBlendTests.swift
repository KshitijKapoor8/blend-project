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
        precondition(blanks.matchPercent == nil && blanks.spots.isEmpty, "Blank categories are not zero-star preferences")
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
        precondition(noShared.matchPercent == nil && noShared.spots.isEmpty)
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
        let swapped = FriendBlend.build(yours: theirs, friends: yours)
        precondition(result.matchPercent == swapped.matchPercent)
        precondition(result.spots.map(\.shopID) == swapped.spots.map(\.shopID))
        let invalid = FriendBlend.build(yours: [rating("a", .nan)], friends: [rating("a", 4)])
        precondition(invalid.matchPercent == nil && invalid.spots.isEmpty)
        precondition(FeedComment.validatedText(" \n ") == nil)
        precondition(FeedComment.validatedText(" Hello \n") == "Hello")
        precondition(FeedComment.validatedText(String(repeating: "a", count: 501)) == nil)
        precondition(FeedComment.validatedText(String(repeating: "😀", count: 250)) != nil)
        precondition(FeedComment.validatedText(String(repeating: "😀", count: 251)) == nil)
        print("Friend Blend and comment validation checks passed.")
    }
}
