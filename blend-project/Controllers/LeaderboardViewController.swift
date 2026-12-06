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
        case .nearby:  return "Nearby"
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
    case participationRequired
}

// MARK: - Service

protocol LeaderboardService {
    func fetchLeaderboard(scope: LeaderboardScope) async throws -> [LeaderboardEntry]
    func nearbyParticipation() async throws -> Bool
    func setNearbyParticipation(_ enabled: Bool) async throws
}

extension LeaderboardService {
    func nearbyParticipation() async throws -> Bool { false }
    func setNearbyParticipation(_ enabled: Bool) async throws { throw LeaderboardError.participationRequired }
}

/// Builds the board from the data the app already has:
/// accepted friends (FriendsService) and each person's ratings (FeedService).
struct FriendsLeaderboardService: LeaderboardService {
    private let friends = FriendsService()
    private let feed = FeedService()

    func nearbyParticipation() async throws -> Bool {
        guard let uid = Auth.auth().currentUser?.uid else { throw LeaderboardError.signedOut }
        return try await NearbyProfilePublisher.isEnabled(uid: uid)
    }

    func setNearbyParticipation(_ enabled: Bool) async throws {
        guard let uid = Auth.auth().currentUser?.uid else { throw LeaderboardError.signedOut }
        if enabled {
            let name = try await friends.discoveryProfile(for: uid).name
            let ratings = try await feed.ratings(by: uid)
            try await NearbyProfilePublisher.enable(uid: uid, name: name,
                                                    shopCount: LeaderboardCounts.distinctShops(ratings))
        } else {
            try await NearbyProfilePublisher.disable(uid: uid)
        }
    }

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

            let result = try await withThrowingTaskGroup(of: LeaderboardEntry?.self) { group in
                // Current user: must succeed.
                group.addTask {
                    let ratings = try await feed.ratings(by: uid)
                    return LeaderboardEntry(id: uid, name: myName,
                                            shopCount: LeaderboardCounts.distinctShops(ratings),
                                            isCurrentUser: true, connection: nil)
                }
                // Friends: skip anyone whose ratings can't be read rather than failing the whole board.
                for connection in accepted {
                    let profile = connection.otherProfile(than: uid)
                    group.addTask {
                        guard let ratings = try? await feed.ratings(by: profile.id) else { return nil }
                        return LeaderboardEntry(id: profile.id, name: profile.name,
                                                shopCount: LeaderboardCounts.distinctShops(ratings),
                                                isCurrentUser: false, connection: connection)
                    }
                }
                var result: [LeaderboardEntry] = []
                for try await entry in group { if let entry { result.append(entry) } }
                return result
            }
            guard Auth.auth().currentUser?.uid == uid else { throw LeaderboardError.signedOut }
            return result
        }
    }
}

// MARK: - Nearby participation

/// Only members who explicitly join publish a coarse search coordinate.
/// No saved address, place name, area key, email, or GPS location is published.
enum NearbyProfilePublisher {
    static func savedArea() -> (lat: Double, lng: Double, miles: Double)? {
        guard let saved = UserDefaults.standard.dictionary(forKey: "discoverSearchArea"),
              let lat = saved["latitude"] as? Double, let lng = saved["longitude"] as? Double,
              let miles = saved["radius"] as? Double,
              lat.isFinite, lng.isFinite, miles.isFinite,
              (-90...90).contains(lat), (-180...180).contains(lng), (0.5...50).contains(miles) else { return nil }
        return (lat, lng, miles)
    }

    static func isEnabled(uid: String) async throws -> Bool {
        let data = try await Firestore.firestore().collection("users").document(uid).getDocument(source: .server).data()
        guard Auth.auth().currentUser?.uid == uid else { throw LeaderboardError.signedOut }
        return data?["nearbyLeaderboardEnabled"] as? Bool == true
    }

    private static func record(uid: String, name: String, shopCount: Int) throws -> [String: Any] {
        guard let area = savedArea() else { throw LeaderboardError.noArea }
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw FriendsError.profileUnavailable }
        return ["userId": uid, "name": name, "shopCount": shopCount,
                "lat": (area.lat * 100).rounded() / 100, "lng": (area.lng * 100).rounded() / 100,
                "updatedAt": FieldValue.serverTimestamp()]
    }

    static func enable(uid: String, name: String, shopCount: Int) async throws {
        let data = try record(uid: uid, name: name, shopCount: shopCount)
        guard Auth.auth().currentUser?.uid == uid else { throw LeaderboardError.signedOut }
        let db = Firestore.firestore()
        let batch = db.batch()
        batch.setData(["nearbyLeaderboardEnabled": true], forDocument: db.collection("users").document(uid), merge: true)
        // Replace rather than merge so no old address-derived fields survive.
        batch.setData(data, forDocument: db.collection("nearbyProfiles").document(uid))
        try await batch.commit()
    }

    static func disable(uid: String) async throws {
        guard Auth.auth().currentUser?.uid == uid else { throw LeaderboardError.signedOut }
        let db = Firestore.firestore()
        let batch = db.batch()
        batch.setData(["nearbyLeaderboardEnabled": false], forDocument: db.collection("users").document(uid), merge: true)
        batch.deleteDocument(db.collection("nearbyProfiles").document(uid))
        try await batch.commit()
    }

    static func refresh(uid: String, name: String, shopCount: Int) async throws {
        // Rules recheck consent at commit time, including a concurrent opt-out.
        let data = try record(uid: uid, name: name, shopCount: shopCount)
        guard Auth.auth().currentUser?.uid == uid else { throw LeaderboardError.signedOut }
        try await Firestore.firestore().collection("nearbyProfiles").document(uid).setData(data)
    }
}

extension FriendsLeaderboardService {
    fileprivate func nearbyEntries(uid: String) async throws -> [LeaderboardEntry] {
        guard let area = NearbyProfilePublisher.savedArea() else { throw LeaderboardError.noArea }
        guard try await NearbyProfilePublisher.isEnabled(uid: uid) else { throw LeaderboardError.participationRequired }
        let ratings = try await feed.ratings(by: uid)
        let myShops = LeaderboardCounts.distinctShops(ratings)
        let myName = try await friends.discoveryProfile(for: uid).name
        try await NearbyProfilePublisher.refresh(uid: uid, name: myName, shopCount: myShops)
        let latitudeSpan = area.miles / 69.0 + 0.01 // Include rounding at the edge of the search.
        let snapshot = try await Firestore.firestore().collection("nearbyProfiles")
            .whereField("lat", isGreaterThanOrEqualTo: max(-90, area.lat - latitudeSpan))
            .whereField("lat", isLessThanOrEqualTo: min(90, area.lat + latitudeSpan))
            .limit(to: 100).getDocuments(source: .server)
        guard Auth.auth().currentUser?.uid == uid else { throw LeaderboardError.signedOut }
        let center = CLLocation(latitude: area.lat, longitude: area.lng)
        var entries = snapshot.documents.compactMap { doc -> LeaderboardEntry? in
            let data = doc.data()
            guard let userId = data["userId"] as? String, userId != uid,
                  let la = data["lat"] as? Double, let lo = data["lng"] as? Double,
                  CLLocation(latitude: la, longitude: lo).distance(from: center) <= area.miles * 1609.344,
                  let name = data["name"] as? String, let count = data["shopCount"] as? Int else { return nil }
            return LeaderboardEntry(id: userId, name: name, shopCount: count, isCurrentUser: false, connection: nil)
        }
        entries.append(LeaderboardEntry(id: uid, name: myName, shopCount: myShops, isCurrentUser: true, connection: nil))
        return entries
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
    @Published private(set) var nearbyEnabled = false
    @Published private(set) var changingParticipation = false
    @Published private(set) var participationError: String?
    private var requestID = UUID()

    private let service: LeaderboardService
    private var cache: [LeaderboardScope: [LeaderboardEntry]] = [:]

    init(service: LeaderboardService) {
        self.service = service
    }

    func load(forceRefresh: Bool = false) async {
        let requested = scope
        let request = UUID()
        requestID = request

        if requested == .nearby {
            state = .loading // Confirm participation before showing a cached nearby board.
        } else if !forceRefresh, let cached = cache[requested] {
            state = .loaded(cached)
        } else if cache[requested] == nil {
            state = .loading
        }

        do {
            if requested == .nearby {
                let enabled = try await service.nearbyParticipation()
                guard requestID == request, !Task.isCancelled, requested == scope else { return }
                nearbyEnabled = enabled
                guard enabled else {
                    cache.removeValue(forKey: .nearby)
                    state = .unavailable("Join nearby rankings to see participating members.")
                    return
                }
            }
            let entries = try await service.fetchLeaderboard(scope: requested)
            guard requestID == request, !Task.isCancelled, requested == scope else { return }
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
        } catch LeaderboardError.participationRequired {
            guard requestID == request, !Task.isCancelled, requested == scope else { return }
            nearbyEnabled = false
            cache.removeValue(forKey: .nearby)
            state = .unavailable("Join nearby rankings to see participating members.")
        } catch LeaderboardError.noArea {
            if requestID == request, !Task.isCancelled, requested == scope {
                state = .unavailable("Choose a location in Discover to see nearby rankings.")
            }
        } catch LeaderboardError.signedOut {
            if requestID == request, !Task.isCancelled, requested == scope { state = .unavailable("Sign in to see the leaderboard.") }
        } catch {
            if requestID == request, !Task.isCancelled, requested == scope {
                if requested == .friends, let cached = cache[requested] { state = .loaded(cached) }
                else { state = .failed("Couldn't load the leaderboard.") }
            }
        }
    }
    func setNearbyParticipation(_ enabled: Bool) async {
        guard !changingParticipation else { return }
        changingParticipation = true
        participationError = nil
        requestID = UUID()
        defer { changingParticipation = false }
        do {
            try await service.setNearbyParticipation(enabled)
            nearbyEnabled = enabled
            cache.removeValue(forKey: .nearby)
            if enabled { await load(forceRefresh: true) }
            else if scope == .nearby { state = .unavailable("You're not sharing a nearby profile.") }
        } catch LeaderboardError.noArea {
            participationError = "Choose a location in Discover before joining."
        } catch {
            participationError = "Couldn't update nearby participation. Check your connection and try again."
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
                    if viewModel.scope == .nearby {
                        nearbyParticipation
                            .padding(.top, 16)
                    }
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

    private var nearbyParticipation: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Joining shares your name, café count, and approximate Discover location (about 1 km) with signed-in members. Your saved address is never shared. Leave anytime to remove your nearby profile.")
                .font(.subheadline)
                .foregroundColor(Theme.espresso)
            Button(viewModel.nearbyEnabled ? "Leave nearby rankings" : "Join nearby rankings") {
                Task { await viewModel.setNearbyParticipation(!viewModel.nearbyEnabled) }
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.espresso)
            .disabled(viewModel.changingParticipation)
            .accessibilityIdentifier("nearbyParticipation")
            if let error = viewModel.participationError {
                Text(error).font(.subheadline).foregroundColor(Theme.espresso)
            }
            Text("Nearby rankings show a limited sample of participating members. Counts and approximate locations update when members refresh Nearby.")
                .font(.footnote)
                .foregroundColor(Theme.espresso.opacity(0.75))
        }
        .padding(14)
        .background(Theme.card)
        .clipShape(RoundedRectangle(cornerRadius: 8))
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
                    .disabled(entry.isCurrentUser)
                    .accessibilityHint(entry.isCurrentUser ? "Your ranking" : "Opens this member’s profile")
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
                guard !entry.isCurrentUser, let uid = Auth.auth().currentUser?.uid else { return }
                if let connection = entry.connection, connection.status == .accepted {
                    nav?.pushViewController(FriendProfileViewController(connection: connection, user: uid), animated: true)
                } else {
                    nav?.pushViewController(NearbyMemberViewController(entry: entry), animated: true)
                }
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
