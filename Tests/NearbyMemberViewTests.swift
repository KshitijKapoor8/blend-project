import XCTest
import UIKit
import FirebaseFirestore
@testable import blend_project

@MainActor
final class NearbyMemberViewTests: XCTestCase {
    private static var retainedRoots: [UIViewController] = []
    override func setUp() async throws { try await Firestore.firestore().disableNetwork() }

    func testPublicProfileSendsOneRequestAndShowsPending() async throws {
        let service = MemberFixture()
        let page = makePage(service)
        let nav = show(page)
        defer { nav.dismiss(animated: false) }
        try await Task.sleep(for: .milliseconds(100))
        let action = button(page)
        XCTAssertEqual(action.configuration?.title, "Add friend")
        XCTAssertTrue(action.isEnabled)
        if let window = page.view.window {
            let attachment = XCTAttachment(image: UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            })
            attachment.name = "Nearby public profile"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        XCTAssertEqual(labels(page).first { $0.accessibilityIdentifier == "nearbyMemberName" }?.text, "Avery")
        XCTAssertEqual(labels(page).first { $0.accessibilityIdentifier == "nearbyMemberCount" }?.text, "6 cafés rated")
        XCTAssertFalse(labels(page).contains { $0.text?.contains("Full private review") == true })
        action.sendActions(for: .touchUpInside)
        action.sendActions(for: .touchUpInside)
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(service.requests, 1)
        XCTAssertEqual(action.configuration?.title, "Request sent")
        XCTAssertFalse(action.isEnabled)
    }

    func testRequestFailureAllowsRetry() async throws {
        let service = MemberFixture()
        service.failRequest = true
        let page = makePage(service)
        let nav = show(page)
        defer { nav.dismiss(animated: false) }
        try await Task.sleep(for: .milliseconds(100))
        button(page).sendActions(for: .touchUpInside)
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(button(page).configuration?.title, "Add friend")
        XCTAssertTrue(button(page).isEnabled)
        XCTAssertTrue(labels(page).contains { $0.text?.contains("Couldn't update") == true })
    }

    func testDiscoveryDisabledCannotSendRequest() async throws {
        let service = MemberFixture()
        service.memberDiscoverable = false
        let page = makePage(service)
        let nav = show(page)
        defer { nav.dismiss(animated: false) }
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(button(page).configuration?.title, "Friend requests unavailable")
        XCTAssertFalse(button(page).isEnabled)
        XCTAssertEqual(service.requests, 0)
    }

    func testDiscoveryRequiresConfirmationBeforeAnyRequest() async throws {
        let service = MemberFixture()
        service.viewerDiscoverable = false
        let page = makePage(service)
        let nav = show(page)
        defer { nav.dismiss(animated: false) }
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(button(page).configuration?.title, "Enable friend discovery")
        button(page).sendActions(for: .touchUpInside)
        XCTAssertTrue(page.presentedViewController is UIAlertController)
        XCTAssertEqual(service.requests, 0)
        XCTAssertEqual(service.enableCalls, 0)
    }

    func testMemberWhoLeftDoesNotShowStaleProfile() async throws {
        let service = MemberFixture()
        service.failLoad = true
        let page = makePage(service)
        let nav = show(page)
        defer { nav.dismiss(animated: false) }
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertTrue(button(page).isHidden)
        XCTAssertNil(labels(page).first { $0.accessibilityIdentifier == "nearbyMemberName" }?.text)
        XCTAssertTrue(labels(page).contains { $0.text?.contains("may have left nearby rankings") == true })
    }

    func testAcceptedFriendOpensExistingFullProfile() async throws {
        let service = MemberFixture()
        service.accepted = true
        let page = makePage(service)
        let nav = show(page)
        defer { nav.dismiss(animated: false) }
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(button(page).configuration?.title, "View friend's profile")
        button(page).sendActions(for: .touchUpInside)
        try await Task.sleep(for: .milliseconds(350))
        XCTAssertTrue(nav.topViewController is FriendProfileViewController)
        XCTAssertEqual(service.requests, 0)
    }

    func testBlendShowsMilesForEachPersonAndMissingLocation() {
        let friend = FriendProfile(id: "sam", name: "Sam", username: "sam")
        let origin = BlendCoordinate(latitude: 30, longitude: -97)!
        let north = BlendCoordinate(latitude: 31, longitude: -97)!
        let rating = BlendCafeRating(shopID: "cafe", shopName: "Café", categories: ["product": 5], coordinate: origin)
        let blend = FriendBlend.build(yours: [rating], friends: [rating], yourLocation: origin, friendLocation: north)
        let page = BlendResultViewController(friend: friend, blend: blend)
        let nav = show(page)
        let distances = labels(page).first { $0.accessibilityIdentifier == "blendSpotDistances-0" }!
        XCTAssertTrue(distances.text!.contains("You: ~0.0 mi"))
        XCTAssertTrue(distances.text!.contains("Sam: ~68."))
        let missingPage = BlendResultViewController(friend: friend, blend: FriendBlend.build(yours: [rating], friends: [rating]))
        missingPage.loadViewIfNeeded()
        XCTAssertTrue(labels(missingPage).first { $0.accessibilityIdentifier == "blendSpotDistances-0" }!.text!.contains("distance unavailable"))
        nav.dismiss(animated: false)
    }

    private func makePage(_ service: MemberFixture) -> NearbyMemberViewController {
        NearbyMemberViewController(entry: LeaderboardEntry(id: "avery", name: "Avery", shopCount: 6,
                                                          isCurrentUser: false, connection: nil),
                                   service: service, currentUserID: { "viewer" })
    }
    private func show(_ page: UIViewController) -> UINavigationController {
        let window = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).first { $0.isKeyWindow }!
        let nav = UINavigationController(rootViewController: page)
        nav.setNavigationBarHidden(true, animated: false)
        if let previous = window.rootViewController { Self.retainedRoots.append(previous) }
        window.rootViewController = nav
        window.makeKeyAndVisible()
        page.loadViewIfNeeded()
        page.view.layoutIfNeeded()
        return nav
    }
    private func descendants(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap { descendants($0) } }
    private func labels(_ page: UIViewController) -> [UILabel] { descendants(page.view).compactMap { $0 as? UILabel } }
    private func button(_ page: UIViewController) -> UIButton {
        descendants(page.view).compactMap { $0 as? UIButton }.first { $0.accessibilityIdentifier == "nearbyMemberAction" }!
    }
}

@MainActor
private final class MemberFixture: NearbyMemberProviding {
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
    func enableDiscovery(viewer: String) async throws { enableCalls += 1; viewerDiscoverable = true }
    func request(viewer: String, memberID: String) async throws {
        if failRequest { throw NSError(domain: "Fixture", code: 1) }
        requests += 1
    }
}
