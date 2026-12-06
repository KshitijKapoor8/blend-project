import Foundation
import MapKit

// Capture public MapKit café identities so Discover and seeded ratings use the same IDs.
@main
struct ExportCafes {
    @MainActor static func main() async throws {
        var rows: [[String: Any]] = []
        var seen = Set<String>()
        for (latitude, longitude) in [(30.2672, -97.7431), (30.305, -97.733), (30.240, -97.770), (30.280, -97.710)] {
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = "coffee"
            request.resultTypes = .pointOfInterest
            request.pointOfInterestFilter = MKPointOfInterestFilter(including: [.cafe])
            request.region = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: latitude, longitude: longitude), latitudinalMeters: 10000, longitudinalMeters: 10000)
            request.regionPriority = .required
            let result = try await MKLocalSearch(request: request).start()
            for item in result.mapItems where item.pointOfInterestCategory == .cafe {
                let coordinate = item.location.coordinate
                let raw = item.identifier?.rawValue ?? String(format: "%@-%.5f-%.5f", item.name ?? "shop", coordinate.latitude, coordinate.longitude)
                let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-"))
                let id = String(raw.unicodeScalars.map { allowed.contains($0) ? Character($0) : "-" })
                guard seen.insert(id).inserted else { continue }
                rows.append(["id": id, "name": item.name ?? "Café", "address": item.address?.fullAddress ?? "Austin, TX", "latitude": coordinate.latitude, "longitude": coordinate.longitude])
            }
        }
        let data = try JSONSerialization.data(withJSONObject: rows, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
        print("Exported \(rows.count) MapKit cafés")
    }
}
