import XCTest
import UIKit
import FirebaseAuth
import FirebaseFirestore
import MapKit
@testable import blend_project

@MainActor
final class DemoShowcaseTests: XCTestCase {
    private var window: UIWindow {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).first { $0.isKeyWindow }!
    }
    private static var retained: [UIViewController] = []
    func testSeededPresentationScreens() async throws {
        let auth = try await Auth.auth().signIn(withEmail: "aarav@blend.test", password: "BlendDemo123!")
        let uid = auth.user.uid
        let db = Firestore.firestore()
        let links = try await FriendsService().connectionsForUser(uid)
        let feed = try await FeedService().items(for: uid)
        let own = try await FeedService().ratings(by: uid)
        XCTAssertEqual(links.filter { $0.status == .accepted }.count, 3)
        XCTAssertEqual(own.count, 21)
        XCTAssertEqual(feed.count, 50)
        XCTAssertFalse(feed.contains { $0.author.name.contains("Demo") })
        let service = FriendsLeaderboardService()
        let ranks = try await service.fetchLeaderboard(scope: .friends)
        XCTAssertEqual(ranks.map(\.shopCount).sorted(by: >), [31, 24, 21, 18])
        _ = try await service.fetchLeaderboard(scope: .nearby)
        let tabs = UIStoryboard(name: "Main", bundle: nil).instantiateViewController(withIdentifier: "MainTabs") as! MainTabBarController
        if let root = window.rootViewController { Self.retained.append(root) }
        window.rootViewController = tabs
        window.makeKeyAndVisible()
        tabs.loadViewIfNeeded()
        tabs.selectedIndex = 1
        try await Task.sleep(for: .seconds(2))
        capture("01 Feed")
        tabs.selectedIndex = 3
        try await Task.sleep(for: .seconds(2))
        capture("02 Leaderboard")
        tabs.selectedIndex = 4
        try await Task.sleep(for: .seconds(2))
        let profilePage = (tabs.selectedViewController as! UINavigationController).topViewController!
        let taste = try XCTUnwrap(descendants(profilePage.view).first { $0.accessibilityIdentifier == "profileTasteSummary" })
        XCTAssertTrue(descendants(taste).contains { $0.accessibilityLabel == "Coffee & drinks" && $0.accessibilityValue == "3.7 out of 5" })
        XCTAssertTrue(descendants(taste).contains { $0.accessibilityLabel == "Atmosphere" && $0.accessibilityValue == "3.9 out of 5" })
        capture("03 Profile")
        let ownNav = tabs.selectedViewController as! UINavigationController
        ownNav.pushViewController(SavedRatingViewController(rating: own[0].reviewData, updatedAt: own[0].updatedAt, ratingID: own[0].id), animated: false)
        try await Task.sleep(for: .milliseconds(300))
        capture("04 Your full review")
        ownNav.popViewController(animated: false)
        tabs.selectedIndex = 2
        try await Task.sleep(for: .seconds(1))
        capture("05 Pick a friend")
        let friend = links.first { $0.otherProfile(than: uid).name == "Karnika" }!.otherProfile(than: uid)
        let blend = try await FriendBlendService().blend(with: friend, for: uid)
        XCTAssertGreaterThan(blend.sharedCafeCount, 8)
        XCTAssertFalse(blend.spots.isEmpty)
        XCTAssertTrue(blend.spots.contains { $0.yourScoreEstimated || $0.friendScoreEstimated })
        XCTAssertTrue(blend.spots.allSatisfy { $0.yourDistanceMiles != nil && $0.friendDistanceMiles != nil })
        print("Presentation Blend: \(blend.matchPercent ?? -1)% from \(blend.sharedCafeCount) shared cafés; top \(blend.spots.first!.shopName)")
        let blendNav = tabs.selectedViewController as! UINavigationController
        blendNav.pushViewController(BlendResultViewController(friend: friend, blend: blend), animated: false)
        try await Task.sleep(for: .milliseconds(400))
        capture("06 Blend with Karnika")
        blendNav.popViewController(animated: false)
        blendNav.pushViewController(CoffeePreferencesViewController(), animated: false)
        try await Task.sleep(for: .seconds(1))
        capture("07 Preferences")
        blendNav.popViewController(animated: false)
        tabs.selectedIndex = 1
        let featured = feed.first { $0.author.name == "Karnika" }!
        let comments = try await FeedCommentsService().load(ratingID: featured.rating.id)
        XCTAssertEqual(comments.count, 3)
        let names = Dictionary(links.map { $0.otherProfile(than: uid) }.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        let commentsPage = UINavigationController(rootViewController: FeedCommentsViewController(ratingID: featured.rating.id, ownerID: friend.id, viewer: uid, names: names))
        tabs.present(commentsPage, animated: false)
        try await Task.sleep(for: .seconds(1))
        capture("08 Comments")
        tabs.dismiss(animated: false)
        tabs.selectedIndex = 3
        let friendNav = UINavigationController(rootViewController: FriendProfileViewController(connection: links.first { $0.otherProfile(than: uid).name == "Kshitij" }!, user: uid))
        friendNav.setNavigationBarHidden(true, animated: false)
        tabs.present(friendNav, animated: false)
        try await Task.sleep(for: .seconds(1))
        capture("09 Kshitij profile")
        tabs.dismiss(animated: false)
        // Resolve a real MapKit item so the café page uses the same identity as Discover.
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = "Proud Mary Coffee 2043 South Lamar Austin"
        request.region = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 30.2483, longitude: -97.7693), latitudinalMeters: 1000, longitudinalMeters: 1000)
        let result = try await MKLocalSearch(request: request).start()
        let item = try XCTUnwrap(result.mapItems.first { $0.name?.contains("Proud Mary") == true })
        let summary = try await ShopService().summary(for: CafeIdentity.shopID(for: item))
        XCTAssertEqual(summary.count, 4)
        tabs.selectedIndex = 0
        let discoverNav = tabs.selectedViewController as! UINavigationController
        discoverNav.pushViewController(CafeDetailViewController(cafe: NearbyCafe(item, from: CLLocationCoordinate2D(latitude: 30.28, longitude: -97.74))), animated: false)
        try await Task.sleep(for: .seconds(2))
        capture("10 Cafe detail")
        discoverNav.popViewController(animated: false)
        tabs.selectedIndex = 1
        _ = db
    }
    private func descendants(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap { descendants($0) } }
    private func capture(_ name: String) {
        window.layoutIfNeeded()
        let attachment = XCTAttachment(image: UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        })
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
