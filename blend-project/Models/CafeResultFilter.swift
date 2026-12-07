import MapKit

enum CafeVisitFilter: CaseIterable {
    case all
    case rated
    case notSaved

    var title: String {
        switch self {
        case .all: return "All cafés"
        case .rated: return "Rated"
        case .notSaved: return "Not saved"
        }
    }

    var menuTitle: String {
        switch self {
        case .all: return "All cafés"
        case .rated: return "Rated on this device"
        case .notSaved: return "Not in saved ratings"
        }
    }
}

/// Shared with saved rating IDs so map and list use the same café identity.
enum CafeIdentity {
    static func shopID(for item: MKMapItem) -> String {
        let raw: String
        if let identifier = item.identifier?.rawValue, !identifier.isEmpty {
            raw = identifier
        } else {
            let coordinate = item.location.coordinate
            raw = String(format: "%@-%.5f-%.5f", item.name ?? "shop", coordinate.latitude, coordinate.longitude)
        }
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-"))
        return String(raw.unicodeScalars.map { allowed.contains($0) ? Character($0) : "-" })
    }
}

enum CafeResultFilter {
    static func apply(_ cafes: [NearbyCafe], query: String, visit: CafeVisitFilter,
                      ratedShopIDs: Set<String>) -> [NearbyCafe] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return cafes.filter { cafe in
            // One search box matches either the café's name or its address.
            let searched = [cafe.mapItem.name, cafe.mapItem.address?.fullAddress]
            guard text.isEmpty || searched.contains(where: { ($0 ?? "").localizedCaseInsensitiveContains(text) })
            else { return false }
            let rated = ratedShopIDs.contains(CafeIdentity.shopID(for: cafe.mapItem))
            switch visit {
            case .all: return true
            case .rated: return rated
            case .notSaved: return !rated
            }
        }
    }
}
