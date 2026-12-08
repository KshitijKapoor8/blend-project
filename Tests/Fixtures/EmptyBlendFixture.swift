// Test double used by Tests/CoffeePreferencesViewTests.swift.
import Foundation
@testable import blend_project

@MainActor
final class EmptyBlendFixture: FriendBlendProviding {
    func availableFriends(for uid: String) async throws -> [FriendProfile] { [] }
    func blend(with friend: FriendProfile, for uid: String) async throws -> FriendBlend { FriendBlend.build(yours: [], friends: []) }
}
