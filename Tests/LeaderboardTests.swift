import XCTest
import SwiftUI
import FirebaseFirestore
@testable import blend_project

@MainActor
final class LeaderboardTests: XCTestCase {
    override func setUp() async throws { try await Firestore.firestore().disableNetwork() }
    func testRanksAndFriendsNavigation() {
        let saved = UserDefaults.standard.object(forKey: "discoverSearchArea")
        UserDefaults.standard.removeObject(forKey: "discoverSearchArea")
        defer { if let saved { UserDefaults.standard.set(saved, forKey: "discoverSearchArea") } }
        let tabs = UIStoryboard(name: "Main", bundle: nil).instantiateViewController(withIdentifier: "MainTabs") as! MainTabBarController
        let window = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).first { $0.isKeyWindow }!
        window.rootViewController = tabs
        window.makeKeyAndVisible()
        tabs.loadViewIfNeeded()
        XCTAssertEqual(tabs.viewControllers?.map { $0.tabBarItem.title ?? "" }, ["Discover", "Feed", "Blend", "Ranks", "Profile"])
        tabs.openFriends()
        let nav = tabs.selectedViewController as! UINavigationController
        XCTAssertTrue(nav.topViewController is FriendsViewController)
        XCTAssertEqual(nav.viewControllers.count, 2)
    }
    func testConcurrentRefreshKeepsNewestResult() async throws {
        let service = ControlledService()
        let model = LeaderboardViewModel(service: service)
        let first = Task { await model.load(forceRefresh: true) }
        try await waitForRequests(service, count: 1)
        let second = Task { await model.load(forceRefresh: true) }
        try await waitForRequests(service, count: 2)
        service.finish(1, name: "Newer result")
        await second.value
        XCTAssertEqual(name(model), "Newer result")
        service.finish(0, name: "Older result")
        await first.value
        XCTAssertEqual(name(model), "Newer result", "The older request must not overwrite the latest board")
    }
    func testNearbyOptInScreen() async throws {
        let service = ParticipationService()
        let model = LeaderboardViewModel(service: service)
        model.scope = .nearby
        let host = UIHostingController(rootView: LeaderboardView(viewModel: model))
        let window = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).first { $0.isKeyWindow }!
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(service.fetches, 0)
        let attachment = XCTAttachment(image: UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        })
        attachment.name = "Nearby opt-in screen"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
    func testNearbyRequiresOptInAndSupportsLeaving() async {
        let service = ParticipationService()
        let model = LeaderboardViewModel(service: service)
        model.scope = .nearby
        await model.load()
        XCTAssertFalse(model.nearbyEnabled)
        XCTAssertEqual(service.fetches, 0)
        await model.setNearbyParticipation(true)
        XCTAssertTrue(model.nearbyEnabled)
        XCTAssertTrue(service.enabled)
        XCTAssertEqual(service.fetches, 1)
        service.failNextFetch = true
        await model.load(forceRefresh: true)
        if case .failed = model.state {} else { XCTFail("A failed nearby refresh must offer retry, not leave a spinner") }
        service.failNextChange = true
        await model.setNearbyParticipation(false)
        XCTAssertTrue(model.nearbyEnabled, "A failed opt-out must not falsely claim sharing stopped")
        XCTAssertNotNil(model.participationError)
        await model.setNearbyParticipation(false)
        XCTAssertFalse(model.nearbyEnabled)
        XCTAssertFalse(service.enabled)
        if case .unavailable = model.state {} else { XCTFail("Leaving must clear nearby results") }
    }
    func testCancelledRefreshCannotPopulateCache() async throws {
        let service = ControlledService()
        let model = LeaderboardViewModel(service: service)
        let request = Task { await model.load() }
        try await waitForRequests(service, count: 1)
        request.cancel()
        service.finish(0, name: "Cancelled result")
        await request.value
        if case .loading = model.state {} else { XCTFail("Cancelled data was applied") }
    }
    private func name(_ model: LeaderboardViewModel) -> String? {
        if case .loaded(let entries) = model.state { return entries.first?.name }
        return nil
    }
    private func waitForRequests(_ service: ControlledService, count: Int) async throws {
        for _ in 0..<200 {
            if service.pending.count >= count { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTFail("Request was not started")
    }
}
@MainActor
private final class ControlledService: LeaderboardService {
    var pending: [CheckedContinuation<[LeaderboardEntry], Error>] = []
    func fetchLeaderboard(scope: LeaderboardScope) async throws -> [LeaderboardEntry] {
        try await withCheckedThrowingContinuation { pending.append($0) }
    }
    func finish(_ index: Int, name: String) {
        pending[index].resume(returning: [LeaderboardEntry(id: "viewer", name: name, shopCount: 1, isCurrentUser: true, connection: nil)])
    }
}

@MainActor
private final class ParticipationService: LeaderboardService {
    var enabled = false
    var fetches = 0
    var failNextChange = false
    var failNextFetch = false
    func nearbyParticipation() async throws -> Bool { enabled }
    func setNearbyParticipation(_ value: Bool) async throws {
        if failNextChange { failNextChange = false; throw NSError(domain: "Fixture", code: 1) }
        enabled = value
    }
    func fetchLeaderboard(scope: LeaderboardScope) async throws -> [LeaderboardEntry] {
        fetches += 1
        if failNextFetch { failNextFetch = false; throw NSError(domain: "Fixture", code: 2) }
        return [LeaderboardEntry(id: "viewer", name: "Newer result", shopCount: 2, isCurrentUser: true, connection: nil)]
    }
}
