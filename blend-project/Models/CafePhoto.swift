import Foundation

/// A photo someone attached to their rating of a café.
struct CafePhoto: Equatable {
    let url: URL
    let date: Date
    let isOwn: Bool

    init?(urlString: String?, date: Date, isOwn: Bool) {
        guard let url = urlString.flatMap(URL.init(string:)), url.scheme == "https" else { return nil }
        self.url = url
        self.date = date
        self.isOwn = isOwn
    }

    static func gallery(own: CafePhoto?, friends: [CafePhoto]) -> [CafePhoto] {
        Array(((own.map { [$0] } ?? []) + friends).sorted { $0.date > $1.date }.prefix(12))
    }
}
