import UIKit
import FirebaseAuth

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard scene is UIWindowScene else { return }
        Task { @MainActor in
            do {
                _ = try await Auth.auth().signIn(withEmail: "aarav@blend.test", password: "BlendDemo123!")
                if let uid = Auth.auth().currentUser?.uid {
                    _ = try await FriendsService().connectionsForUser(uid)
                    _ = try await FeedService().items(for: uid)
                    _ = try await FriendsLeaderboardService().fetchLeaderboard(scope: .nearby)
                    _ = try await CoffeePreferenceService().load(user: uid)
                }
                let tabs = UIStoryboard(name: "Main", bundle: nil).instantiateViewController(withIdentifier: "MainTabs") as! MainTabBarController
                tabs.loadViewIfNeeded()
                tabs.selectedIndex = 1
                self.window?.rootViewController = tabs
                self.window?.makeKeyAndVisible()
            } catch {
                let page = UIViewController()
                page.view.backgroundColor = .blendCream
                let message = UILabel()
                message.text = "Start the local demo emulators and run the seed script, then relaunch Blend Preview."
                message.numberOfLines = 0
                message.textColor = .blendInk
                message.translatesAutoresizingMaskIntoConstraints = false
                page.view.addSubview(message)
                NSLayoutConstraint.activate([
                    message.centerYAnchor.constraint(equalTo: page.view.centerYAnchor),
                    message.leadingAnchor.constraint(equalTo: page.view.leadingAnchor, constant: 24),
                    message.trailingAnchor.constraint(equalTo: page.view.trailingAnchor, constant: -24)
                ])
                self.window?.rootViewController = page
                self.window?.makeKeyAndVisible()
            }
        }
    }
}
