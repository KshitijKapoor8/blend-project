import FirebaseAuth
import UIKit

final class MainTabBarController: UITabBarController {
    private var ranksNavigation: UINavigationController?

    /// Friends now lives behind the Ranks tab (header "add friend" button),
    /// so this switches to Ranks and opens the Friends screen.
    func openFriends() {
        guard let ranks = ranksNavigation else { return }
        ranks.popToRootViewController(animated: false)
        ranks.pushViewController(FriendsViewController(), animated: false)
        selectedViewController = ranks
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

    override func viewDidLoad() {
        super.viewDidLoad()
        if let uid = Auth.auth().currentUser?.uid {
            FriendsService().publishSharedProfile(for: uid)
        }
        Task { await NearbyProfilePublisher.publishSelf() }
        let discover = BlendNavigationController(rootViewController: DiscoverViewController())
        discover.setNavigationBarHidden(true, animated: false)
        discover.tabBarItem = UITabBarItem(title: "Discover", image: UIImage(systemName: "safari"), tag: 0)

        let feed = FeedViewController()
        feed.tabBarItem = UITabBarItem(title: "Feed", image: UIImage(systemName: "line.3.horizontal"), tag: 1)

        let blend = BlendNavigationController(rootViewController: BlendViewController())
        blend.setNavigationBarHidden(true, animated: false)
        blend.tabBarItem = UITabBarItem(title: "Blend", image: Self.blendIcon(), tag: 2)

        // Replaces the old Friends tab. Friends is reachable from the leaderboard header.
        let ranks = LeaderboardView.makeTab()
        ranksNavigation = ranks as? UINavigationController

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
