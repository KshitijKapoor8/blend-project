// Test double used by Tests/LeaderboardTests.swift.
import Foundation
@testable import blend_project

@MainActor
final class ControlledService: LeaderboardService {
    var pending: [CheckedContinuation<[LeaderboardEntry], Error>] = []
    func fetchLeaderboard(scope: LeaderboardScope) async throws -> [LeaderboardEntry] {
        try await withCheckedThrowingContinuation { pending.append($0) }
    }
    func finish(_ index: Int, name: String) {
        pending[index].resume(returning: [LeaderboardEntry(id: "viewer", name: name, shopCount: 1, isCurrentUser: true, connection: nil)])
    }
}
