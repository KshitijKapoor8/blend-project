// Test double used by Tests/NearbyMemberViewTests.swift.
import Foundation
@testable import blend_project

@MainActor
final class MemberFixture: NearbyMemberProviding {
    var requests = 0
    var failRequest = false
    var memberDiscoverable = true
    var accepted = false
    var viewerDiscoverable = true
    var failLoad = false
    var enableCalls = 0
    func load(memberID: String, viewer: String) async throws -> NearbyMember {
        if failLoad { throw NSError(domain: "Fixture", code: 2) }
        let connection: FriendConnection? = accepted || requests > 0 ? FriendConnection(
            id: "pair", sender: viewer, recipient: memberID, status: accepted ? .accepted : .pending,
            senderProfile: FriendProfile(id: viewer, name: "Viewer", username: "viewer"),
            recipientProfile: FriendProfile(id: memberID, name: "Avery", username: "avery")) : nil
        return NearbyMember(id: memberID, name: "Avery", shopCount: 6, connection: connection,
                            viewerDiscoverable: viewerDiscoverable, memberDiscoverable: memberDiscoverable)
    }
    func enableDiscovery(viewer: String) async throws {
        enableCalls += 1
        viewerDiscoverable = true
    }
    func request(viewer: String, memberID: String) async throws {
        if failRequest { throw NSError(domain: "Fixture", code: 1) }
        requests += 1
    }
}
