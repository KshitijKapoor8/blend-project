import UIKit
import FirebaseCore
import FirebaseAuth
import FirebaseFirestore
import FirebaseStorage

// Used only in the generated simulator preview, never the regular app target.
@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let options = FirebaseOptions(googleAppID: "1:1234567890:ios:1234567890abcdef", gcmSenderID: "1234567890")
        options.projectID = "demo-blend-showcase"
        options.apiKey = "fake-api-key"
        options.storageBucket = "demo-blend-showcase.appspot.com"
        FirebaseApp.configure(options: options)
        Auth.auth().useEmulator(withHost: "127.0.0.1", port: 9198)
        let settings = Firestore.firestore().settings
        settings.host = "127.0.0.1:8288"
        settings.isSSLEnabled = false
        settings.cacheSettings = MemoryCacheSettings()
        Firestore.firestore().settings = settings
        // No photo upload service is needed for this fixture. Never fall back to production Storage.
        Storage.storage().useEmulator(withHost: "127.0.0.1", port: 9298)
        UserDefaults.standard.set(["name": "Austin", "latitude": 30.280, "longitude": -97.740, "radius": 5.0], forKey: "discoverSearchArea")
        return true
    }
    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        UISceneConfiguration(name: "Default Configuration", sessionRole: session.role)
    }
}
