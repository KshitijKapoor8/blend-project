import XCTest
import UIKit
import FirebaseFirestore
@testable import blend_project

@MainActor
final class CoffeePreferencesViewTests: XCTestCase {
    private static var retainedRoots: [UIViewController] = []
    override func setUp() async throws { try await Firestore.firestore().disableNetwork() }

    func testSurveySavesFivePercentStepsAndReturns() async throws {
        let service = PreferenceFixture()
        let (page, nav) = show(service)
        try await Task.sleep(for: .milliseconds(100))
        let views = descendants(page.view)
        let sliders = views.compactMap { $0 as? UISlider }
        XCTAssertEqual(sliders.count, 5)
        let product = sliders.first { $0.accessibilityIdentifier == "priority-product" }!
        product.value = 44.6
        product.sendActions(for: .valueChanged)
        XCTAssertEqual(product.value, 45, accuracy: 0.001)
        product.accessibilityDecrement()
        XCTAssertEqual(product.value, 40, accuracy: 0.001)
        product.accessibilityIncrement()
        XCTAssertEqual(product.value, 45, accuracy: 0.001)
        XCTAssertEqual(views.compactMap { $0 as? UILabel }.first { $0.accessibilityIdentifier == "coffeePreferencesTotal" }?.text, "Total: 100%")
        let plus = views.compactMap { $0 as? UIButton }.first { $0.accessibilityIdentifier == "increase-product" }!
        plus.sendActions(for: .touchUpInside)
        XCTAssertEqual(product.value, 50, accuracy: 0.001)
        views.compactMap { $0 as? UIButton }.first { $0.accessibilityIdentifier == "decrease-product" }!.sendActions(for: .touchUpInside)
        XCTAssertEqual(product.value, 45, accuracy: 0.001)
        let save = views.compactMap { $0 as? UIButton }.first { $0.accessibilityIdentifier == "saveCoffeePreferences" }!
        XCTAssertTrue(save.isEnabled)
        if let window = page.view.window {
            let attachment = XCTAttachment(image: UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            })
            attachment.name = "Coffee priorities survey"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        save.sendActions(for: .touchUpInside)
        try await Task.sleep(for: .milliseconds(400))
        XCTAssertEqual(service.record?.percentages["product"], 45)
        XCTAssertEqual(service.saves, 1)
        XCTAssertEqual(service.record?.percentages.values.reduce(0, +), 100)
        XCTAssertFalse(nav.topViewController is CoffeePreferencesViewController)
    }

    func testFailedSaveKeepsSurveyChoices() async throws {
        let service = PreferenceFixture()
        service.failSave = true
        let (page, _) = show(service)
        try await Task.sleep(for: .milliseconds(100))
        let views = descendants(page.view)
        let product = views.compactMap { $0 as? UISlider }.first { $0.accessibilityIdentifier == "priority-product" }!
        product.value = 45
        product.sendActions(for: .valueChanged)
        let save = views.compactMap { $0 as? UIButton }.first { $0.accessibilityIdentifier == "saveCoffeePreferences" }!
        save.sendActions(for: .touchUpInside)
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(product.value, 45, accuracy: 0.001)
        XCTAssertTrue(save.isEnabled)
        XCTAssertTrue(views.compactMap { $0 as? UILabel }.contains { $0.text?.contains("Couldn't save") == true })
    }

    func testDefaultsRemoveCustomPreferences() async throws {
        let service = PreferenceFixture()
        service.record = .initial
        let (page, _) = show(service)
        try await Task.sleep(for: .milliseconds(100))
        descendants(page.view).compactMap { $0 as? UIButton }.first { $0.accessibilityIdentifier == "defaultCoffeePreferences" }!.sendActions(for: .touchUpInside)
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertNil(service.record)
        XCTAssertEqual(service.saves, 1)
    }

    func testFirstBlendPromptCanBeSkippedWithoutSaving() async throws {
        let uid = "priority-prompt-fixture"
        let keys = ["coffeePreferencesPromptSeen-\(uid)", "coffeePreferencesSaved-\(uid)"]
        let old = keys.map { UserDefaults.standard.object(forKey: $0) }
        keys.forEach { UserDefaults.standard.removeObject(forKey: $0) }
        defer {
            for (key, value) in zip(keys, old) {
                if let value { UserDefaults.standard.set(value, forKey: key) }
                else { UserDefaults.standard.removeObject(forKey: key) }
            }
        }
        let page = BlendViewController(service: EmptyBlendFixture(), currentUserID: { uid })
        _ = attach(page)
        try await Task.sleep(for: .milliseconds(100))
        let buttons = descendants(page.view).compactMap { $0 as? UIButton }
        let personalize = buttons.first { $0.accessibilityIdentifier == "personalizeBlend" }!
        XCTAssertFalse(personalize.superview!.isHidden)
        buttons.first { $0.title(for: .normal) == "Not now" }!.sendActions(for: .touchUpInside)
        XCTAssertTrue(personalize.superview!.isHidden)
        XCTAssertTrue(UserDefaults.standard.bool(forKey: keys[0]))
        XCTAssertFalse(UserDefaults.standard.bool(forKey: keys[1]))
        let reopened = BlendViewController(service: EmptyBlendFixture(), currentUserID: { uid })
        _ = attach(reopened)
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertTrue(descendants(reopened.view).first { $0.accessibilityIdentifier == "personalizeBlend" }!.superview!.isHidden)
    }

    func testSettingsEntryAndTasteMatchLabel() {
        let settings = UIStoryboard(name: "Main", bundle: nil).instantiateViewController(withIdentifier: "Settings") as! SettingsViewController
        settings.loadViewIfNeeded()
        XCTAssertTrue(descendants(settings.view).contains { $0.accessibilityIdentifier == "coffeePreferencesSettings" })
        let friend = FriendProfile(id: "sam", name: "Sam", username: "sam")
        let page = BlendResultViewController(friend: friend, blend: FriendBlend.build(yours: [], friends: []))
        page.loadViewIfNeeded()
        XCTAssertTrue(descendants(page.view).compactMap { $0 as? UILabel }.contains { $0.text == "taste match" })
    }

    private func show(_ service: PreferenceFixture) -> (CoffeePreferencesViewController, UINavigationController) {
        let page = CoffeePreferencesViewController(service: service, currentUserID: { "fixture" })
        return (page, attach(page))
    }
    private func attach(_ page: UIViewController) -> UINavigationController {
        let nav = UINavigationController(rootViewController: UIViewController())
        nav.setNavigationBarHidden(true, animated: false)
        let window = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).first { $0.isKeyWindow }!
        if let previous = window.rootViewController { Self.retainedRoots.append(previous) }
        window.rootViewController = nav
        window.makeKeyAndVisible()
        nav.pushViewController(page, animated: false)
        page.view.layoutIfNeeded()
        return nav
    }
    private func descendants(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap { descendants($0) } }
}

@MainActor
private final class PreferenceFixture: CoffeePreferenceProviding {
    var record: CoffeePreferences?
    var failSave = false
    var saves = 0
    func load(user: String) async throws -> CoffeePreferences? { record }
    func save(_ preferences: CoffeePreferences?, user: String) async throws {
        if failSave { throw NSError(domain: "Fixture", code: 1) }
        record = preferences
        saves += 1
    }
}

@MainActor
private final class EmptyBlendFixture: FriendBlendProviding {
    func availableFriends(for uid: String) async throws -> [FriendProfile] { [] }
    func blend(with friend: FriendProfile, for uid: String) async throws -> FriendBlend { FriendBlend.build(yours: [], friends: []) }
}
