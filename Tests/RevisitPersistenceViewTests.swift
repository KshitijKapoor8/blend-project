// Hosted simulator check: prepare and clean fixtures using firebase/demo/prepare-revisit-regression.mjs.
import XCTest
import UIKit
import FirebaseCore
import FirebaseAuth
import FirebaseFirestore
@testable import blend_project

@MainActor
final class RevisitPersistenceTests: XCTestCase {
    private static var retainedRoots: [UIViewController] = []
    func testActualRateScreenPreservesLegacyFeedAndCountsRevisits() async throws {
        guard FirebaseApp.app()?.options.projectID == "demo-blend-showcase",
              Firestore.firestore().settings.host == "127.0.0.1:8288" else {
            throw XCTSkip("Requires the generated local showcase preview and temporary regression fixtures")
        }
        let user = try await Auth.auth().signIn(withEmail: "aarav@blend.test", password: "BlendDemo123!").user.uid
        try await Task.sleep(for: .milliseconds(800))
        let window = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).first { $0.isKeyWindow }!
        let nav = UINavigationController(rootViewController: UIViewController())
        if let root = window.rootViewController { Self.retainedRoots.append(root) }
        window.rootViewController = nav
        window.makeKeyAndVisible()
        let db = Firestore.firestore()
        for (key, expectedActivity) in [("legacy-new", "new"), ("legacy-revisit", "revisit")] {
            let ref = db.collection("ratings").document(user + "_regression-" + key)
            let original = try await ref.getDocument(source: .server).data()!
            let oldDate = original["updatedAt"] as! Timestamp
            let page = try await open("regression-" + key, revisit: false, nav: nav)
            XCTAssertFalse(descendants(page.view).compactMap { $0 as? UISwitch }.first!.isOn)
            page.commentTextView.text = "Typo fixed without another visit"
            page.ratingViews.first { $0.tag == 0 }!.rating = 5
            try await post(page, nav: nav)
            let stored = try await ref.getDocument(source: .server).data()!
            XCTAssertEqual((stored["postedAt"] as! Timestamp).dateValue(), oldDate.dateValue())
            XCTAssertEqual(stored["activity"] as? String, expectedActivity)
            XCTAssertEqual(stored["visitCount"] as? Int, 4)
            XCTAssertNil(stored["ratingCount"])
            let summary = try await ShopService().summary(for: "regression-" + key)
            XCTAssertEqual(summary.count, 1)
            XCTAssertEqual(summary.average("product"), 5)
            let feed = try await FeedService().ratings(by: user)
            let edited = feed.first { $0.id == ref.documentID }!
            XCTAssertEqual(edited.postedAt, oldDate.dateValue())
            XCTAssertEqual(edited.isRevisit, expectedActivity == "revisit")
            let second = try await open("regression-" + key, revisit: false, nav: nav)
            second.commentTextView.text = "Second edit keeps the same feed date"
            try await post(second, nav: nav)
            let again = try await ref.getDocument(source: .server).data()!
            XCTAssertEqual((again["postedAt"] as! Timestamp).dateValue(), oldDate.dateValue())
        }
        let ref = db.collection("ratings").document(user + "_regression-atomic")
        for expected in 2...3 {
            let page = try await open("regression-atomic", revisit: true, nav: nav)
            XCTAssertTrue(descendants(page.view).compactMap { $0 as? UISwitch }.first!.isOn)
            page.ratingViews.first { $0.tag == 0 }!.rating = expected == 2 ? 5 : 4
            try await post(page, nav: nav)
            let saved = try await ref.getDocument(source: .server).data()!
            XCTAssertEqual(saved["visitCount"] as? Int, expected)
            XCTAssertEqual(saved["ratingCount"] as? Int, expected)
            XCTAssertEqual(saved["activity"] as? String, "revisit")
            let summary = try await ShopService().summary(for: "regression-atomic")
            XCTAssertEqual(summary.count, 1)
            XCTAssertEqual(summary.average("product"), expected == 2 ? 5 : 4)
        }
    }
    private func open(_ id: String, revisit: Bool, nav: UINavigationController) async throws -> RateViewController {
        let page = UIStoryboard(name: "Main", bundle: nil).instantiateViewController(withIdentifier: "Rate") as! RateViewController
        page.shopId = id
        page.shopName = id
        page.startsAsRevisit = revisit
        nav.pushViewController(page, animated: false)
        page.loadViewIfNeeded()
        for _ in 0..<100 {
            if page.ratingViews.first?.isUserInteractionEnabled == true { return page }
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTFail("Rating did not load")
        return page
    }
    private func post(_ page: RateViewController, nav: UINavigationController) async throws {
        page.postRatingTapped(UIButton(type: .system))
        for _ in 0..<100 {
            if nav.topViewController !== page { return }
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTFail("Rating save did not finish: \(String(describing: page.presentedViewController))")
    }
    private func descendants(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap { descendants($0) } }
}
