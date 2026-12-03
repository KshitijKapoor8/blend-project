import MapKit

@MainActor
final class CafeSearchService {
    private var searches: [MKLocalSearch] = []
    func cancel() {
        searches.forEach { $0.cancel() }
        searches = []
    }

    /// Cafes anywhere whose name matches, such as "Stumptown" or "Blue Bottle New York".
    func cafes(named name: String, origin: CLLocationCoordinate2D?) async throws -> [NearbyCafe] {
        cancel()
        // The second wording finds cafes when the text is also a place name, like "Denver".
        let tasks = [name, name + " coffee"].map { text in
            Task { try await self.items(matching: text, origin: origin) }
        }
        var found: [MKMapItem] = []
        var failure: Error?
        for task in tasks {
            do { found += try await task.value } catch { failure = error }
        }
        try Task.checkCancellation()
        if found.isEmpty, let failure { throw failure }
        return NearbyCafe.sorted(found.filter { $0.pointOfInterestCategory == .cafe }, from: origin)
    }

    /// Cafes closest to an address, city, or ZIP code anywhere.
    func cafes(nearAddress address: String, origin: CLLocationCoordinate2D?) async throws
        -> [NearbyCafe]
    {
        cancel()
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = address
        request.resultTypes = .address
        guard let place = try await start(MKLocalSearch(request: request)).first?.location else {
            return []
        }
        let near = CafeSearchArea(name: address, coordinate: place.coordinate, radiusMiles: 5)
        async let closest = items(center: place.coordinate, radius: near.radiusMeters)
        async let wider = items(in: CafeSearchTile.covering(near).rect)
        let found = try await closest + wider.filter { $0.pointOfInterestCategory == .cafe }
        try Task.checkCancellation()
        // Ordered by the searched address; the distance shown is still from the chosen location.
        return NearbyCafe.sorted(found, from: place.coordinate).map {
            NearbyCafe($0.mapItem, from: origin)
        }
    }

    func items(center: CLLocationCoordinate2D, radius: Double) async throws -> [MKMapItem] {
        let request = MKLocalPointsOfInterestRequest(center: center, radius: radius)
        request.pointOfInterestFilter = MKPointOfInterestFilter(including: [.cafe])
        return try await start(MKLocalSearch(request: request))
    }

    func items(in rect: MKMapRect) async throws -> [MKMapItem] {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = "coffee"
        request.resultTypes = .pointOfInterest
        request.pointOfInterestFilter = MKPointOfInterestFilter(including: [.cafe])
        request.region = MKCoordinateRegion(rect)
        request.regionPriority = .required
        return try await start(MKLocalSearch(request: request))
    }

    private func items(matching text: String, origin: CLLocationCoordinate2D?) async throws
        -> [MKMapItem]
    {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = text
        request.resultTypes = .pointOfInterest
        request.pointOfInterestFilter = MKPointOfInterestFilter(including: [.cafe])
        if let origin {
            request.region = MKCoordinateRegion(
                center: origin, latitudinalMeters: 20_000, longitudinalMeters: 20_000)
            request.regionPriority = .default
        }
        return try await start(MKLocalSearch(request: request))
    }

    private func start(_ search: MKLocalSearch) async throws -> [MKMapItem] {
        try Task.checkCancellation()
        searches.append(search)
        defer { searches.removeAll { $0 === search } }
        do {
            return try await search.start().mapItems
        } catch let error as MKError where error.code == .placemarkNotFound {
            return []
        }
    }
}
