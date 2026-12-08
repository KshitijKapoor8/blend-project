// Hosted UIKit regression checks; image loading is injected and no network is used.
import XCTest
import UIKit
@testable import blend_project

@MainActor final class FeedAvatarTests: XCTestCase {
    func testPhotosAndReuseOnBothFeedCardTypes() async throws {
        let first = URL(string: "https://example.com/first.jpg")!
        let second = URL(string: "https://example.com/second.jpg")!
        let red = solidImage(.red)
        let blue = solidImage(.blue)
        let cells: [FeedCardCell] = [
            FeedReviewCell(style: .default, reuseIdentifier: nil),
            FeedActivityCell(style: .default, reuseIdentifier: nil)
        ]
        for cell in cells {
            let loader = AvatarFixtureLoader()
            cell.avatarImageLoader = { url in await loader.image(for: url) }
            let initial = FriendProfile(id: "first", name: "First Person", username: "first", photoURL: first)
            let newer = FriendProfile(id: "second", name: "Second Person", username: "second", photoURL: second)
            configure(cell, initial)
            try await waitUntil { loader.pending[first.absoluteString] != nil }
            configure(cell, newer)
            try await waitUntil { loader.pending[second.absoluteString] != nil }
            let photo = try XCTUnwrap(profilePhoto(in: cell))
            XCTAssertTrue(photo.isHidden)
            loader.pending.removeValue(forKey: second.absoluteString)!.resume(returning: blue)
            try await waitUntil { photo.image === blue }
            XCTAssertTrue(photo.image === blue)
            XCTAssertFalse(photo.isHidden)
            loader.pending.removeValue(forKey: first.absoluteString)!.resume(returning: red)
            try await Task.sleep(for: .milliseconds(20))
            XCTAssertTrue(photo.image === blue, "A late response never paints another person's photo")
            cell.prepareForReuse()
            XCTAssertNil(photo.image)
            XCTAssertTrue(photo.isHidden)
            configure(cell, FriendProfile(id: "none", name: "No Photo", username: "none"))
            XCTAssertEqual(cell.avatar.text, "NP")
            XCTAssertTrue(photo.isHidden)
            configure(cell, newer)
            try await waitUntil { loader.pending[second.absoluteString] != nil }
            loader.pending.removeValue(forKey: second.absoluteString)!.resume(returning: nil)
            try await Task.sleep(for: .milliseconds(20))
            XCTAssertTrue(photo.isHidden)
            XCTAssertEqual(cell.avatar.text, "SP", "Failed downloads retain initials")
        }
    }

    func testPostPageUsesTheSameProfilePhoto() async throws {
        let image = solidImage(.green)
        let profile = FriendProfile(id: "person", name: "Photo Person", username: "photo",
                                    photoURL: URL(string: "https://example.com/profile.jpg"))
        let rating = FeedRating(id: "post", userId: profile.id, shopName: "Cafe", score: 4,
                                categories: ["product": 4], comment: "Good", photoURL: nil, likedBy: [],
                                createdAt: Date(), updatedAt: Date())
        let header = FeedPostHeader(item: FeedItem(rating: rating, author: profile, kind: .review),
                                    avatarLoader: { _ in image })
        let photo = try XCTUnwrap(profilePhoto(in: header))
        try await waitUntil { photo.image === image }
        XCTAssertFalse(photo.isHidden)
    }

    private func solidImage(_ color: UIColor) -> UIImage {
        let bounds = CGRect(x: 0, y: 0, width: 20, height: 20)
        return UIGraphicsImageRenderer(size: bounds.size).image { context in
            color.setFill()
            context.fill(bounds)
        }
    }

    private func profilePhoto(in view: UIView) -> UIImageView? {
        descendants(view)
            .compactMap { $0 as? UIImageView }
            .first { $0.accessibilityIdentifier == "feedProfilePhoto" }
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<100 {
            if condition() {
                return
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertTrue(condition())
    }

    private func configure(_ cell: FeedCardCell, _ profile: FriendProfile) {
        let rating = FeedRating(id: "rating", userId: profile.id, shopName: "Cafe", score: 4,
                                categories: ["product": 4], comment: "Good coffee", photoURL: nil, likedBy: [],
                                createdAt: Date(), updatedAt: Date())
        let item = FeedItem(rating: rating, author: profile, kind: .review)
        if let review = cell as? FeedReviewCell {
            review.configure(with: item, viewer: "viewer")
        } else if let activity = cell as? FeedActivityCell {
            activity.configure(with: item, viewer: "viewer")
        }
    }

    private func descendants(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap { descendants($0) } }
}
