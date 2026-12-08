// Test double used by Tests/LeaderboardTests.swift.
import Foundation
@testable import blend_project

@MainActor
final class ParticipationService: LeaderboardService {
    var enabled = false
    var fetches = 0
    var failNextChange = false
    var failNextFetch = false
    func nearbyParticipation() async throws -> Bool { enabled }
    func setNearbyParticipation(_ value: Bool) async throws {
        if failNextChange {
            failNextChange = false
            throw NSError(domain: "Fixture", code: 1)
        }
        enabled = value
    }
    func fetchLeaderboard(scope: LeaderboardScope) async throws -> [LeaderboardEntry] {
        fetches += 1
        if failNextFetch {
            failNextFetch = false
            throw NSError(domain: "Fixture", code: 2)
        }
        return [LeaderboardEntry(id: "viewer", name: "Newer result", shopCount: 2, isCurrentUser: true, connection: nil)]
    }
}
