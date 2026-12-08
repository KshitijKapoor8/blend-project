// Test double used by Tests/SocialBlendViewTests.swift.
import Foundation
@testable import blend_project

@MainActor
final class FixtureBlendService: FriendBlendProviding {
    func availableFriends(for uid: String) async throws -> [FriendProfile] {
        [FriendProfile(id: "sam", name: "Sam", username: "sam")]
    }
    func blend(with friend: FriendProfile, for uid: String) async throws -> FriendBlend {
        FriendBlend.build(yours: [BlendCafeRating(shopID: "oak", shopName: "Oak Coffee", categories: ["product": 5])],
                          friends: [BlendCafeRating(shopID: "oak", shopName: "Oak Coffee", categories: ["product": 4])])
    }
}
