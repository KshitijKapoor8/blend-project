// Test double used by Tests/FeedAvatarViewTests.swift: holds each image request until the test answers it.
import UIKit

@MainActor
final class AvatarFixtureLoader {
    var pending: [String: CheckedContinuation<UIImage?, Never>] = [:]

    func image(for url: URL) async -> UIImage? {
        let key = url.absoluteString
        return await withCheckedContinuation { pending[key] = $0 }
    }
}
