import XCTest
import UIKit
import FirebaseAuth
import FirebaseCore
import FirebaseFirestore
@testable import blend_project

@MainActor final class BlendRecommendationTests: XCTestCase {
    private static var retained: [UIViewController] = []

    func testCurrentRatingsLoadWithoutOpeningFeed() async throws {
        guard FirebaseApp.app()?.options.projectID == "demo-blend-showcase" else {
            throw XCTSkip("Local showcase only")
        }
        let uid = try await Auth.auth().signIn(withEmail: "aarav@blend.test", password: "BlendDemo123!").user.uid
        let cached = try await Firestore.firestore().collection("ratings")
            .whereField("userId", isEqualTo: uid)
            .getDocuments(source: .cache)
        XCTAssertTrue(cached.isEmpty, "Test starts without warming Feed or Profile")
        let service = FriendBlendService()
        let people = try await service.availableFriends(for: uid)
        XCTAssertEqual(people.count, 3)
        let friend = try XCTUnwrap(people.first { $0.name == "Karnika" })
        let result = try await service.blend(with: friend, for: uid)
        XCTAssertEqual(result.sharedCafeCount, 16)
        XCTAssertTrue(result.recommendationsForYou.contains { $0.yourScoreEstimated })
        XCTAssertTrue(result.recommendationsForYou.contains { !$0.yourScoreEstimated })
        XCTAssertTrue(result.recommendationsForYou.allSatisfy { !$0.friendScoreEstimated })
    }

    func testOnlyBothRatedAndNewToYouAreShown() throws {
        func rating(_ id: String, _ name: String, _ stars: Double) -> BlendCafeRating {
            BlendCafeRating(shopID: id, shopName: name, categories: [
                "product": stars, "vibe": stars, "service": stars, "seating": stars, "location": stars
            ])
        }
        let result = FriendBlend.build(
            yours: [rating("shared", "Shared Café", 4), rating("own", "Your Only Café", 5)],
            friends: [rating("shared", "Shared Café", 5), rating("friend", "New Café", 5)])
        let friend = FriendProfile(id: "friend", name: "Karnika", username: "karnika")
        let page = BlendResultViewController(friend: friend, blend: result)
        let window = try XCTUnwrap(UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first { $0.isKeyWindow })
        if let root = window.rootViewController {
            Self.retained.append(root)
        }
        window.rootViewController = UINavigationController(rootViewController: page)
        window.makeKeyAndVisible()
        page.loadViewIfNeeded()
        window.layoutIfNeeded()
        let labels = descendants(page.view).compactMap { $0 as? UILabel }
        XCTAssertEqual(labels.filter { $0.text == "Both rated" }.count, 1)
        XCTAssertEqual(labels.filter { $0.text == "New to you" }.count, 1)
        XCTAssertFalse(labels.contains {
            $0.text?.contains("Your Only Café") == true || $0.text?.contains("New to Karnika") == true
        })
        XCTAssertTrue(labels.contains { $0.text?.contains("(estimated)") == true })
        let screenshot = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        let attachment = XCTAttachment(image: screenshot)
        attachment.name = "Both rated and new to you"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func descendants(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap { descendants($0) } }
}
