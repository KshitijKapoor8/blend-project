import MapKit

/// A café marker on the map.
final class CafePin: NSObject, MKAnnotation {
    let cafe: NearbyCafe
    let coordinate: CLLocationCoordinate2D
    let title: String?
    let subtitle: String?

    init(cafe: NearbyCafe) {
        self.cafe = cafe
        coordinate = cafe.mapItem.location.coordinate
        title = cafe.mapItem.name ?? "Coffee shop"
        subtitle = cafe.distanceText
    }
}
