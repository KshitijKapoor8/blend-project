import FirebaseAuth
import UIKit

final class MainTabBarController: UITabBarController {
    /// Open friend management without changing the selected tab or its navigation stack.
    func openFriends() {
        guard presentedViewController == nil else { return }
        let friends = FriendsViewController()
        let navigation = BlendNavigationController(rootViewController: friends)
        navigation.setNavigationBarHidden(true, animated: false)
        navigation.modalPresentationStyle = .pageSheet
        navigation.sheetPresentationController?.detents = [.large()]
        navigation.sheetPresentationController?.prefersGrabberVisible = true
        friends.onClose = { [weak navigation] in navigation?.dismiss(animated: true) }
        friends.onPendingRequestsChanged = { [weak self] count in
            self?.viewControllers?.first { $0.tabBarItem.tag == 1 }?.tabBarItem.badgeValue = count == 0 ? nil : String(count)
        }
        present(navigation, animated: true)
    }

    private static func blendIcon() -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 28, height: 22)).image { _ in
            UIColor.black.setStroke()
            for x in [0.0, 10.0] {
                let circle = UIBezierPath(ovalIn: CGRect(x: x, y: 2, width: 18, height: 18))
                circle.lineWidth = 1.5
                circle.stroke()
            }
        }.withRenderingMode(.alwaysTemplate)
    }

    private var checkedPreferences = false

    /// A new tab bar is made on every sign-up and login. Ask for coffee preferences then,
    /// until they're saved; "Skip for now" only skips this session.
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !checkedPreferences, let uid = Auth.auth().currentUser?.uid else { return }
        checkedPreferences = true
        if UserDefaults.standard.bool(forKey: "coffeePreferencesSaved-\(uid)") { return }
        Task { [weak self] in
            let saved: CoffeePreferences?
            do {
                saved = try await CoffeePreferenceService().load(user: uid)
            } catch {
                return // Offline or unreadable: don't risk asking someone who already answered.
            }
            guard saved == nil, let self, Auth.auth().currentUser?.uid == uid,
                  self.presentedViewController == nil else { return }
            let survey = BlendNavigationController(rootViewController: CoffeePreferencesViewController(onboarding: true))
            survey.setNavigationBarHidden(true, animated: false)
            survey.modalPresentationStyle = .fullScreen
            self.present(survey, animated: true)
        }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        if let uid = Auth.auth().currentUser?.uid {
            FriendsService().publishSharedProfile(for: uid)
        }
        let discover = BlendNavigationController(rootViewController: DiscoverViewController())
        discover.setNavigationBarHidden(true, animated: false)
        discover.tabBarItem = UITabBarItem(title: "Discover", image: UIImage(systemName: "safari"), tag: 0)

        let feed = FeedViewController()
        feed.tabBarItem = UITabBarItem(title: "Feed", image: UIImage(systemName: "line.3.horizontal"), tag: 1)

        let blend = BlendNavigationController(rootViewController: BlendViewController())
        blend.setNavigationBarHidden(true, animated: false)
        blend.tabBarItem = UITabBarItem(title: "Blend", image: Self.blendIcon(), tag: 2)

        let ranks = LeaderboardView.makeTab()

        let profile = storyboard!.instantiateViewController(withIdentifier: "Profile")
        let profileNavigation = BlendNavigationController(rootViewController: profile)
        profileNavigation.setNavigationBarHidden(true, animated: false)
        profileNavigation.tabBarItem = UITabBarItem(title: "Profile", image: UIImage(systemName: "person"), tag: 4)
        viewControllers = [discover, feed, blend, ranks, profileNavigation]
        tabBar.tintColor = .blendEspresso
        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = .blendCream
        tabBar.standardAppearance = appearance
        tabBar.scrollEdgeAppearance = appearance
    }
}
