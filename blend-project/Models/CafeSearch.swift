import CoreLocation
import MapKit

struct CafeSearchArea {
    let name: String
    let coordinate: CLLocationCoordinate2D
    let radiusMiles: Double

    static func validatedRadius(_ text: String, locale: Locale = .current) -> Double? {
        let normalized = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: locale.decimalSeparator ?? ".", with: ".")
        guard let value = Double(normalized), value.isFinite, (0.5...50).contains(value) else { return nil }
        return value
    }

    var radiusMeters: Double { radiusMiles * 1_609.344 }
    var summary: String { "\(name) · \(radiusMiles.formatted()) mi" }
}

struct NearbyCafe {
    let mapItem: MKMapItem
    let distanceMeters: Double

    /// Nil when no location has been chosen to measure from.
    var distanceText: String? {
        guard distanceMeters.isFinite else { return nil }
        return String(format: "%.1f mi", distanceMeters / 1_609.344)
    }

    /// Nearest first, without duplicates and with no distance limit.
    static func sorted(_ items: [MKMapItem], from origin: CLLocationCoordinate2D?) -> [NearbyCafe] {
        var seen = Set<String>()
        let cafes = items.filter {
            seen.insert("\($0.name ?? "")|\($0.location.coordinate.latitude)|\($0.location.coordinate.longitude)").inserted
        }.map { NearbyCafe($0, from: origin) }
        return origin == nil ? cafes : cafes.sorted { $0.distanceMeters < $1.distanceMeters }
    }

    /// MapKit's search region is a hint, so enforce the circular radius ourselves.
    static func filtered(_ items: [MKMapItem], in area: CafeSearchArea) -> [NearbyCafe] {
        let origin = CLLocation(latitude: area.coordinate.latitude, longitude: area.coordinate.longitude)
        var seen = Set<String>()
        return items.compactMap { item in
            let coordinate = item.location.coordinate
            let distance = origin.distance(from: CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude))
            guard distance <= area.radiusMeters else { return nil }
            let key = "\(item.name ?? "")|\(coordinate.latitude)|\(coordinate.longitude)"
            guard seen.insert(key).inserted else { return nil }
            return NearbyCafe(mapItem: item, distanceMeters: distance)
        }.sorted { $0.distanceMeters < $1.distanceMeters }
    }
}

extension NearbyCafe {
    init(_ item: MKMapItem, from origin: CLLocationCoordinate2D?) {
        let distance = origin.map {
            CLLocation(latitude: $0.latitude, longitude: $0.longitude).distance(from: item.location)
        }
        self.init(mapItem: item, distanceMeters: distance ?? .infinity)
    }
}
