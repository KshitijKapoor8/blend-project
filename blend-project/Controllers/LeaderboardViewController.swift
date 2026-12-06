import SwiftUI
import Combine
import UIKit
import FirebaseAuth
import FirebaseFirestore
import CoreLocation

// MARK: - Theme (reuses the app's existing UIColors)

private enum Theme {
    static let background = Color(uiColor: .blendCream)
    static let card       = Color(uiColor: .blendCard)
    static let line       = Color(uiColor: .blendLine)
    static let highlight  = Color(uiColor: .blendHighlight)
    static let espresso   = Color(uiColor: .blendEspresso)
    static let tan        = Color(uiColor: .blendLatte)
    static let softGray   = Color(red: 0.890, green: 0.867, blue: 0.827)
}

// MARK: - Models

enum LeaderboardScope: String, CaseIterable, Identifiable {
    case friends
    case nearby

    var id: String { rawValue }
    var title: String {
        switch self {
        case .friends: return "Friends"
        case .nearby:  return "Everyone nearby"
        }
    }
}

struct LeaderboardEntry: Identifiable {
    let id: String                       // user id
    let name: String
    let shopCount: Int                   // distinct shops rated
    let isCurrentUser: Bool
    let connection: FriendConnection?    // nil for the current user

    var displayName: String { isCurrentUser ? "You" : name }

    var initials: String {
        let letters = name.split(separator: " ").prefix(2).compactMap { $0.first }
        return letters.isEmpty ? "?" : String(letters).uppercased()
    }
}

enum LeaderboardError: Error {
    case signedOut
    case noArea         // no search area saved in Discover yet
}

// MARK: - Service

protocol LeaderboardService {
    func fetchLeaderboard(scope: LeaderboardScope) async throws -> [LeaderboardEntry]
}

/// Builds the board from the data the app already has:
/// accepted friends (FriendsService) and each person's ratings (FeedService).
struct FriendsLeaderboardService: LeaderboardService {
    private let friends = FriendsService()
    private let feed = FeedService()

    func fetchLeaderboard(scope: LeaderboardScope) async throws -> [LeaderboardEntry] {
        guard let uid = Auth.auth().currentUser?.uid else { throw LeaderboardError.signedOut }

        switch scope {
        case .nearby:
            return try await nearbyEntries(uid: uid)

        case .friends:
            let overview = try await friends.overview(for: uid)
            let accepted = overview.connections.filter { $0.status == .accepted }

            let myName = (try? await friends.discoveryProfile(for: uid).name)
                ?? Auth.auth().currentUser?.displayName
                ?? "You"

            return try await withThrowingTaskGroup(of: LeaderboardEntry?.self) { group in
                // Current user: must succeed.
                group.addTask {
                    let ratings = try await feed.ratings(by: uid)
                    return LeaderboardEntry(id: uid, name: myName,
                                            shopCount: Set(ratings.map(\.shopName)).count,
                                            isCurrentUser: true, connection: nil)
                }
                // Friends: skip anyone whose ratings can't be read rather than failing the whole board.
                for connection in accepted {
                    let profile = connection.otherProfile(than: uid)
                    group.addTask {
                        guard let ratings = try? await feed.ratings(by: profile.id) else { return nil }
                        return LeaderboardEntry(id: profile.id, name: profile.name,
                                                shopCount: Set(ratings.map(\.shopName)).count,
                                                isCurrentUser: false, connection: connection)
                    }
                }
                var result: [LeaderboardEntry] = []
                for try await entry in group { if let entry { result.append(entry) } }
                return result
            }
        }
    }
}

// MARK: - Nearby (people within your radius OR in the same named area)

/// Every signed-in user with a saved Discover area publishes ONE small record:
///   nearbyProfiles/{uid}: userId, name, shopCount, lat, lng (rounded ~1 km), areaKey, updatedAt
/// "Location" is the search area saved in Discover (the app has no live GPS).
enum NearbyProfilePublisher {
    static func savedArea() -> (name: String, lat: Double, lng: Double, miles: Double)? {
        guard let saved = UserDefaults.standard.dictionary(forKey: "discoverSearchArea"),
              let name = saved["name"] as? String,
              let lat = saved["latitude"] as? Double,
              let lng = saved["longitude"] as? Double,
              let miles = saved["radius"] as? Double else { return nil }
        return (name, lat, lng, miles)
    }

    /// Lowercased area name, used to match people who picked the same city/area.
    static func areaKey(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    /// Writes my public record: name, total shops, and a coarse (~1 km) location.
    static func publish(uid: String, name: String, shopCount: Int) async {
        guard let area = savedArea() else { return }
        try? await Firestore.firestore().collection("nearbyProfiles").document(uid).setData([
            "userId": uid,
            "name": name,
            "shopCount": shopCount,
            "lat": (area.lat * 100).rounded() / 100,   // ~1 km, never an exact address
            "lng": (area.lng * 100).rounded() / 100,
            "areaKey": areaKey(area.name),
            "updatedAt": FieldValue.serverTimestamp()
        ], merge: true)
    }

    /// Call at app launch so people show up without opening Ranks first.
    static func publishSelf() async {
        guard let uid = Auth.auth().currentUser?.uid, savedArea() != nil,
              let name = try? await FriendsService().discoveryProfile(for: uid).name,
              let ratings = try? await FeedService().ratings(by: uid) else { return }
        await publish(uid: uid, name: name, shopCount: Set(ratings.map(\.shopName)).count)
    }
}

extension FriendsLeaderboardService {
    fileprivate func nearbyEntries(uid: String) async throws -> [LeaderboardEntry] {
        guard let area = NearbyProfilePublisher.savedArea() else { throw LeaderboardError.noArea }

        let meters = area.miles * 1609.344
        let db = Firestore.firestore()

        // 1. My own total and name, and keep my published record current.
        let ratings = try await feed.ratings(by: uid)
        let myShops = Set(ratings.map(\.shopName)).count
        let profileName = try? await friends.discoveryProfile(for: uid).name
        if let profileName {
            await NearbyProfilePublisher.publish(uid: uid, name: profileName, shopCount: myShops)
        }
        let myName = profileName ?? Auth.auth().currentUser?.displayName ?? "You"

        // 2. Two queries at once: a latitude band around me (trimmed to the exact radius
        //    below), and everyone who picked the same named area.
        let latitudeSpan = area.miles / 69.0   // ~69 miles per degree of latitude
        async let bandSnapshot = db.collection("nearbyProfiles")
            .whereField("lat", isGreaterThanOrEqualTo: area.lat - latitudeSpan)
            .whereField("lat", isLessThanOrEqualTo: area.lat + latitudeSpan)
            .limit(to: 500)
            .getDocuments()
        async let areaSnapshot = db.collection("nearbyProfiles")
            .whereField("areaKey", isEqualTo: NearbyProfilePublisher.areaKey(area.name))
            .limit(to: 300)
            .getDocuments()
        let band = try await bandSnapshot
        let sameArea = try? await areaSnapshot

        func entry(from doc: QueryDocumentSnapshot) -> LeaderboardEntry? {
            let data = doc.data()
            guard let userId = data["userId"] as? String, userId != uid else { return nil }
            return LeaderboardEntry(id: userId,
                                    name: data["name"] as? String ?? "Blend member",
                                    shopCount: data["shopCount"] as? Int ?? 0,
                                    isCurrentUser: false, connection: nil)
        }

        // 3. Merge, de-duplicating by user.
        let center = CLLocation(latitude: area.lat, longitude: area.lng)
        var people: [String: LeaderboardEntry] = [:]
        for doc in band.documents {
            let data = doc.data()
            guard let la = data["lat"] as? Double, let lo = data["lng"] as? Double,
                  CLLocation(latitude: la, longitude: lo).distance(from: center) <= meters,
                  let person = entry(from: doc) else { continue }
            people[person.id] = person
        }
        for doc in sameArea?.documents ?? [] {
            if let person = entry(from: doc) { people[person.id] = person }
        }

        // 4. Always include me.
        var entries = Array(people.values)
        entries.append(LeaderboardEntry(id: uid, name: myName, shopCount: myShops,
                                        isCurrentUser: true, connection: nil))
        return Array(entries.sorted { $0.shopCount > $1.shopCount }.prefix(100))
    }
}

// MARK: - View Model

@MainActor
final class LeaderboardViewModel: ObservableObject {
    enum State {
        case loading
        case loaded([LeaderboardEntry])
        case unavailable(String)   // no retry button
        case failed(String)        // retry button
    }

    @Published var scope: LeaderboardScope = .friends
    @Published private(set) var state: State = .loading

    private let service: LeaderboardService
    private var cache: [LeaderboardScope: [LeaderboardEntry]] = [:]

    init(service: LeaderboardService) {
        self.service = service
    }

    func load(forceRefresh: Bool = false) async {
        let requested = scope

        if !forceRefresh, let cached = cache[requested] {
            state = .loaded(cached)
        } else if cache[requested] == nil {
            state = .loading
        }

        do {
            let entries = try await service.fetchLeaderboard(scope: requested)
            // Highest count first; ties broken by name so order is stable.
            let sorted = entries.sorted {
                $0.shopCount != $1.shopCount
                    ? $0.shopCount > $1.shopCount
                    : $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
            }
            cache[requested] = sorted
            if requested == scope { state = .loaded(sorted) }
        } catch is CancellationError {
            // Scope switched or view disappeared.
        } catch LeaderboardError.noArea {
            if requested == scope {
                state = .unavailable("Choose a location in Discover to see nearby rankings.")
            }
        } catch LeaderboardError.signedOut {
            if requested == scope { state = .unavailable("Sign in to see the leaderboard.") }
        } catch {
            if requested == scope, cache[requested] == nil {
                state = .failed("Couldn't load the leaderboard.")
            }
        }
    }
}

// MARK: - Main View

struct LeaderboardView: View {
    @StateObject private var viewModel: LeaderboardViewModel
    private let onOpenFriends: () -> Void
    private let onSelect: (LeaderboardEntry) -> Void

    init(viewModel: @autoclosure @escaping () -> LeaderboardViewModel,
         onOpenFriends: @escaping () -> Void = {},
         onSelect: @escaping (LeaderboardEntry) -> Void = { _ in }) {
        _viewModel = StateObject(wrappedValue: viewModel())
        self.onOpenFriends = onOpenFriends
        self.onSelect = onSelect
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    ScopePicker(selection: $viewModel.scope)
                        .padding(.top, 20)
                    content
                        .padding(.top, 16)
                }
                .padding(.horizontal, 20)
                .padding(.top, 24)
                .padding(.bottom, 24)
            }
            .refreshable { await viewModel.load(forceRefresh: true) }
        }
        .task(id: viewModel.scope) { await viewModel.load() }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Leaderboard")
                    .font(.system(size: 34, weight: .heavy))
                    .foregroundColor(Theme.espresso)
                    .accessibilityAddTraits(.isHeader)
                Text("Ranked by different coffee shops visited")
                    .font(.system(size: 15))
                    .foregroundColor(Theme.espresso.opacity(0.75))
            }
            Spacer()
            Button(action: onOpenFriends) {
                Image(systemName: "person.badge.plus")
                    .font(.system(size: 20))
                    .foregroundColor(Theme.espresso)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Manage friends")
        }
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .loading:
            ProgressView()
                .tint(Theme.espresso)
                .frame(maxWidth: .infinity)
                .padding(.top, 60)

        case .unavailable(let message):
            Text(message)
                .font(.system(size: 15))
                .foregroundColor(Theme.espresso.opacity(0.75))
                .frame(maxWidth: .infinity)
                .padding(.top, 60)

        case .failed(let message):
            VStack(spacing: 12) {
                Text(message)
                    .font(.system(size: 15))
                    .foregroundColor(Theme.espresso.opacity(0.75))
                Button("Try again") {
                    Task { await viewModel.load(forceRefresh: true) }
                }
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(Theme.espresso)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 60)

        case .loaded(let entries):
            LazyVStack(spacing: 12) {
                ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                    Button { onSelect(entry) } label: {
                        LeaderboardRow(rank: index + 1, entry: entry)
                    }
                    .buttonStyle(.plain)
                    .disabled(entry.connection == nil)   // can't open your own row
                }
                if entries.isEmpty {
                    Text(viewModel.scope == .friends
                         ? "Rate a café to get on the board."
                         : "No one else is ranking near you yet.")
                        .font(.system(size: 15))
                        .foregroundColor(Theme.espresso.opacity(0.75))
                        .padding(.top, 24)
                }
                if viewModel.scope == .friends && entries.count == 1 {
                    Text("Add friends to see how you stack up.")
                        .font(.system(size: 15))
                        .foregroundColor(Theme.espresso.opacity(0.75))
                        .padding(.top, 24)
                }
            }
        }
    }
}

// MARK: - Scope Picker

private struct ScopePicker: View {
    @Binding var selection: LeaderboardScope

    var body: some View {
        HStack(spacing: 0) {
            ForEach(LeaderboardScope.allCases) { scope in
                let isSelected = scope == selection
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { selection = scope }
                } label: {
                    Text(scope.title)
                        .font(.system(size: 15, weight: isSelected ? .semibold : .medium))
                        .foregroundColor(isSelected ? .white : Theme.espresso)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(
                            RoundedRectangle(cornerRadius: 6)
                                .fill(isSelected ? Theme.espresso : Color.clear)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 8).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.line, lineWidth: 1))
    }
}

// MARK: - Row

private struct LeaderboardRow: View {
    let rank: Int
    let entry: LeaderboardEntry

    var body: some View {
        HStack(spacing: 14) {
            Text("\(rank)")
                .font(.system(size: 22, weight: .bold))
                .foregroundColor(Theme.espresso)
                .frame(width: 30)

            AvatarView(entry: entry, size: entry.isCurrentUser ? 56 : 52)

            Text(entry.displayName)
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(Theme.espresso)
                .lineLimit(1)

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 0) {
                Text("\(entry.shopCount)")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundColor(Theme.espresso)
                Text(entry.shopCount == 1 ? "shop" : "shops")
                    .font(.system(size: 13))
                    .foregroundColor(Theme.espresso.opacity(0.75))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 6)
            .fill(entry.isCurrentUser ? Theme.highlight : Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 6)
            .stroke(entry.isCurrentUser ? Theme.espresso.opacity(0.8) : Theme.line,
                    lineWidth: entry.isCurrentUser ? 2 : 1))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(rank). \(entry.displayName), \(entry.shopCount) shops")
    }
}

// MARK: - Avatar (initials, like the mockup)

private struct AvatarView: View {
    let entry: LeaderboardEntry
    let size: CGFloat

    private var fill: Color {
        if entry.isCurrentUser { return Theme.espresso }
        // Stable pick so colors don't change between launches.
        let sum = entry.id.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return sum % 2 == 0 ? Theme.softGray : Theme.tan
    }

    var body: some View {
        Circle()
            .fill(fill)
            .frame(width: size, height: size)
            .overlay(
                Text(entry.initials)
                    .font(.system(size: size * 0.31, weight: .bold))
                    .foregroundColor(entry.isCurrentUser ? .white : Theme.espresso)
            )
    }
}

// MARK: - UIKit hosting (use from MainTabBarController)

extension LeaderboardView {
    static func makeTab(service: LeaderboardService = FriendsLeaderboardService()) -> UIViewController {
        weak var nav: UINavigationController?

        let root = LeaderboardView(
            viewModel: LeaderboardViewModel(service: service),
            onOpenFriends: {
                nav?.pushViewController(FriendsViewController(), animated: true)
            },
            onSelect: { entry in
                guard let connection = entry.connection,
                      let uid = Auth.auth().currentUser?.uid else { return }
                nav?.pushViewController(
                    FriendProfileViewController(connection: connection, user: uid),
                    animated: true)
            }
        )

        let host = UIHostingController(rootView: root)
        host.view.backgroundColor = .blendCream

        let navigation = BlendNavigationController(rootViewController: host)
        navigation.setNavigationBarHidden(true, animated: false)
        navigation.tabBarItem = UITabBarItem(title: "Ranks",
                                             image: UIImage(systemName: "chart.bar"),
                                             tag: 3)
        nav = navigation
        return navigation
    }
}

// MARK: - Preview

#if DEBUG
private struct MockLeaderboardService: LeaderboardService {
    func fetchLeaderboard(scope: LeaderboardScope) async throws -> [LeaderboardEntry] {
        [
            .init(id: "1", name: "Kshitij", shopCount: 31, isCurrentUser: false, connection: nil),
            .init(id: "2", name: "Karnika", shopCount: 24, isCurrentUser: false, connection: nil),
            .init(id: "3", name: "Aarav K", shopCount: 21, isCurrentUser: true,  connection: nil),
            .init(id: "4", name: "Pranav T", shopCount: 18, isCurrentUser: false, connection: nil)
        ]
    }
}

struct LeaderboardView_Previews: PreviewProvider {
    static var previews: some View {
        LeaderboardView(viewModel: LeaderboardViewModel(service: MockLeaderboardService()))
    }
}
#endif
