import CoreLocation
import Foundation

/// The location and radius picked on Discover, shared by Discover and the full café list.
extension CafeSearchArea {
    private static let key = "discoverSearchArea"

    static func saved(defaults: UserDefaults = .standard) -> CafeSearchArea? {
        guard let saved = defaults.dictionary(forKey: key),
              let name = saved["name"] as? String,
              let latitude = saved["latitude"] as? Double,
              let longitude = saved["longitude"] as? Double,
              let radius = saved["radius"] as? Double,
              radius.isFinite, (0.5...50).contains(radius) else { return nil }
        let coordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        guard CLLocationCoordinate2DIsValid(coordinate) else { return nil }
        return CafeSearchArea(name: name, coordinate: coordinate, radiusMiles: radius)
    }

    func save(defaults: UserDefaults = .standard) {
        defaults.set(["name": name, "latitude": coordinate.latitude,
                      "longitude": coordinate.longitude, "radius": radiusMiles], forKey: Self.key)
    }

    /// Same place and radius, so loaded results are still valid.
    func matches(_ other: CafeSearchArea?) -> Bool {
        guard let other else { return false }
        return name == other.name && radiusMiles == other.radiusMiles
            && coordinate.latitude == other.coordinate.latitude && coordinate.longitude == other.coordinate.longitude
    }
}
