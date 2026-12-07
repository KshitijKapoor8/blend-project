import CoreLocation
import FirebaseAuth
import UIKit

extension UIViewController {
    /// Opens the Rate screen for one of your saved ratings. It loads the stored stars, comment and photo,
    /// and posting again updates that rating in place.
    func editSavedRating(_ rating: [String: Any]) {
        guard let uid = Auth.auth().currentUser?.uid, rating["userId"] as? String == uid,
              let shopId = rating["shopId"] as? String, !shopId.isEmpty else {
            showMessage("Couldn't edit rating", "Reopen Profile and try again.")
            return
        }
        let storyboard = self.storyboard ?? UIStoryboard(name: "Main", bundle: nil)
        guard let rate = storyboard.instantiateViewController(withIdentifier: "Rate") as? RateViewController else { return }
        rate.shopId = shopId
        rate.shopName = rating["shopName"] as? String ?? "Coffee shop"
        if let location = rating["shopLocation"] as? [String: Double],
           let latitude = location["latitude"], let longitude = location["longitude"] {
            let coordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
            if CLLocationCoordinate2DIsValid(coordinate) { rate.shopCoordinate = coordinate }
        }
        navigationController?.pushViewController(rate, animated: true)
    }
}
