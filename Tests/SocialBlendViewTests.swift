import XCTest
import MapKit
import FirebaseFirestore
@testable import blend_project

// Add this file to a hosted XCTest target for blend-project.
// Tests use injected services and disable Firestore networking before any UI action.
@MainActor
final class SocialBlendViewTests: XCTestCase {
    override func setUp() async throws {
        try await Firestore.firestore().disableNetwork()
    }

    private func descendants(_ view: UIView) -> [UIView] {
        [view] + view.subviews.flatMap(descendants)
    }

    private func show(_ page: UIViewController) -> UIWindow {
        let window = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }.first { $0.isKeyWindow }!
        let navigation = UINavigationController(rootViewController: page)
        navigation.setNavigationBarHidden(true, animated: false)
        window.rootViewController = navigation
        window.makeKeyAndVisible()
        page.view.layoutIfNeeded()
        return window
    }

    func testBlendResultAndNewTab() async throws {
        let friend = FriendProfile(id: "sam", name: "Sam", username: "sam")
        let blend = FriendBlend.build(
            yours: [BlendCafeRating(shopID: "oak", shopName: "Oak Coffee", categories: ["product": 5])],
            friends: [BlendCafeRating(shopID: "oak", shopName: "Oak Coffee", categories: ["product": 4])])
        let page = BlendResultViewController(friend: friend, blend: blend)
        let window = show(page)
        page.view.layoutIfNeeded()
        let labels = descendants(page.view).compactMap { $0 as? UILabel }
        XCTAssertTrue(labels.contains { $0.text == "80%" })
        XCTAssertTrue(labels.contains { $0.text == "1. Oak Coffee" })
        XCTAssertTrue(labels.contains { $0.text?.contains("Together 4.5") == true })
        XCTAssertFalse(descendants(page.view).filter { !$0.isHidden }.contains { $0.hasAmbiguousLayout })
        let screenshot = XCTAttachment(image: UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        })
        screenshot.name = "Friend Blend results"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        page.traitOverrides.preferredContentSizeCategory = .accessibilityExtraExtraExtraLarge
        page.view.layoutIfNeeded()
        let scroll = descendants(page.view).compactMap { $0 as? UIScrollView }.first!
        XCTAssertLessThanOrEqual(scroll.contentSize.width, scroll.bounds.width + 1)
        window.rootViewController = UIViewController()
    }

    func testCommentEntryOnOwnReview() {
        let page = SavedRatingViewController(rating: ["shopName": "My café", "userId": "viewer"],
                                             updatedAt: nil, ratingID: "viewer_cafe")
        let window = show(page)
        XCTAssertNotNil(descendants(page.view).compactMap { $0 as? UIButton }.first {
            $0.configuration?.title == "Read or reply to comments"
        })
        window.rootViewController = UIViewController()
    }

    func testCommentsLoadPostAndInputValidation() async throws {
        let service = FixtureCommentsService()
        let page = FeedCommentsViewController(ratingID: "post", ownerID: "owner", viewer: "viewer",
                                             names: ["owner": "Sam"], service: service, currentUserID: { "viewer" })
        let window = show(page)
        try await Task.sleep(for: .milliseconds(100))
        let views = descendants(page.view)
        let input = views.compactMap { $0 as? UITextView }.first!
        let post = views.compactMap { $0 as? UIButton }.first { $0.configuration?.title == "Post comment" }!
        XCTAssertFalse(post.isEnabled)
        input.text = "   "
        page.textViewDidChange(input)
        XCTAssertFalse(post.isEnabled)
        input.text = "A real comment"
        page.textViewDidChange(input)
        XCTAssertTrue(post.isEnabled)
        post.sendActions(for: .touchUpInside)
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(service.posted, ["A real comment"])
        XCTAssertEqual(input.text, "")
        XCTAssertFalse(post.isEnabled)
        XCTAssertFalse(page.textView(input, shouldChangeTextIn: NSRange(location: 0, length: 0),
                                     replacementText: String(repeating: "x", count: 501)))
        service.failNextPost = true
        input.text = "Keep my comment if posting fails"
        page.textViewDidChange(input)
        post.sendActions(for: .touchUpInside)
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(input.text, "Keep my comment if posting fails")
        XCTAssertTrue(post.isEnabled)
        let allText = NSRange(location: 0, length: input.text.utf16.count)
        XCTAssertTrue(page.textView(input, shouldChangeTextIn: allText,
                                    replacementText: String(repeating: "😀", count: 250)))
        XCTAssertFalse(page.textView(input, shouldChangeTextIn: allText,
                                     replacementText: String(repeating: "😀", count: 251)))
        window.rootViewController = UIViewController()
    }

    func testFeedHeartCommentsAndReuse() {
        let rating = FeedRating(id: "p", userId: "friend", shopName: "Oak Coffee", score: 4,
                                categories: ["product": 5], comment: "Nice coffee", photoURL: nil,
                                likedBy: ["viewer"], createdAt: Date(), updatedAt: Date())
        let item = FeedItem(rating: rating, author: FriendProfile(id: "friend", name: "Sam", username: "sam"), kind: .review)
        let cell = FeedReviewCell(style: .default, reuseIdentifier: nil)
        cell.configure(with: item, viewer: "viewer")
        var hearts = 0
        var threads = 0
        cell.onLike = { hearts += 1 }
        cell.onComment = { threads += 1 }
        let buttons = descendants(cell).compactMap { $0 as? UIButton }
        let heart = buttons.first { $0.accessibilityLabel == "Unlike" }!
        heart.sendActions(for: .touchUpInside)
        buttons.first { $0.accessibilityLabel == "Read or write comments" }!.sendActions(for: .touchUpInside)
        XCTAssertEqual(hearts, 1)
        XCTAssertEqual(threads, 1)
        cell.configure(with: item, viewer: "viewer", likePending: true)
        XCTAssertFalse(heart.isEnabled)
        cell.prepareForReuse()
        XCTAssertNil(cell.onLike)
        XCTAssertNil(cell.onComment)
        let compact = FeedActivityCell(style: .default, reuseIdentifier: nil)
        compact.configure(with: item, viewer: "viewer")
        XCTAssertEqual(descendants(compact).compactMap { $0 as? UIButton }.count, 2)
    }

    func testFriendSelectionOpensVennAndMainTabExists() async throws {
        let page = BlendViewController(service: FixtureBlendService(), currentUserID: { "viewer" })
        let window = show(page)
        try await Task.sleep(for: .milliseconds(100))
        let views = descendants(page.view)
        let table = views.compactMap { $0 as? UITableView }.first!
        XCTAssertEqual(page.tableView(table, numberOfRowsInSection: 0), 1)
        let button = views.compactMap { $0 as? UIButton }.first { $0.accessibilityIdentifier == "createFriendBlend" }!
        XCTAssertFalse(button.isEnabled)
        let screenshot = XCTAttachment(image: UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        })
        screenshot.name = "Blend friend picker"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        page.tableView(table, didSelectRowAt: IndexPath(row: 0, section: 0))
        XCTAssertTrue(button.isEnabled)
        XCTAssertEqual(button.configuration?.title, "Blend with Sam")
        button.sendActions(for: .touchUpInside)
        try await Task.sleep(for: .milliseconds(400))
        XCTAssertTrue(page.navigationController?.topViewController is BlendResultViewController)
        UserDefaults.standard.removeObject(forKey: "lastBlend-viewer-sam")
        window.rootViewController = UIViewController()
    }

    func testMainTabContainsBlend() async throws {
        let saved = UserDefaults.standard.object(forKey: "discoverSearchArea")
        UserDefaults.standard.removeObject(forKey: "discoverSearchArea")
        defer { if let saved { UserDefaults.standard.set(saved, forKey: "discoverSearchArea") } }
        let window = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }.first { $0.isKeyWindow }!
        let tabs = UIStoryboard(name: "Main", bundle: nil).instantiateViewController(withIdentifier: "MainTabs") as! MainTabBarController
        tabs.loadViewIfNeeded()
        tabs.selectedIndex = 2
        window.rootViewController = tabs
        window.makeKeyAndVisible()
        tabs.view.layoutIfNeeded()
        try await Task.sleep(for: .seconds(1))
        XCTAssertEqual(tabs.viewControllers?.compactMap { $0.tabBarItem.title }, ["Discover", "Feed", "Blend", "Friends", "Profile"])
        XCTAssertTrue((tabs.selectedViewController as? UINavigationController)?.topViewController is BlendViewController)
        tabs.openFriends()
        let friends = tabs.selectedViewController as? UINavigationController
        XCTAssertTrue(friends?.topViewController is FriendsViewController, "Friend profiles require a navigation stack")
        XCTAssertEqual(friends?.tabBarItem.tag, 3)
        // Leave the active tab hierarchy attached, matching normal app lifetime.
    }
}

@MainActor
private final class FixtureCommentsService: FeedCommentsProviding {
    var failNextPost = false
    var posted: [String] = []
    func load(ratingID: String) async throws -> [FeedComment] { [] }
    func post(_ text: String, ratingID: String, uid: String) async throws -> FeedComment {
        if failNextPost {
            failNextPost = false
            throw NSError(domain: "Fixture", code: 1)
        }
        posted.append(text)
        return FeedComment(id: "fixture", authorID: uid, text: text, createdAt: Date())
    }
    func delete(_ comment: FeedComment, ratingID: String) async throws {}
}

@MainActor
private final class FixtureBlendService: FriendBlendProviding {
    func availableFriends(for uid: String) async throws -> [FriendProfile] {
        [FriendProfile(id: "sam", name: "Sam", username: "sam")]
    }
    func blend(with friend: FriendProfile, for uid: String) async throws -> FriendBlend {
        FriendBlend.build(yours: [BlendCafeRating(shopID: "oak", shopName: "Oak Coffee", categories: ["product": 5])],
                          friends: [BlendCafeRating(shopID: "oak", shopName: "Oak Coffee", categories: ["product": 4])])
    }
}
