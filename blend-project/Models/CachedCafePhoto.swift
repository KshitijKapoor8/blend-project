import UIKit

/// No network fallback: only show an image already downloaded by existing app flows.
enum CachedCafePhoto {
    static func image(for value: String?, cache: URLCache = .shared) -> UIImage? {
        guard let value, let url = URL(string: value), url.scheme == "https",
              url.host == "firebasestorage.googleapis.com",
              let response = cache.cachedResponse(for: URLRequest(url: url)),
              response.data.count <= 8_000_000 else { return nil }
        return UIImage(data: response.data)
    }
}
