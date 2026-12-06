import UIKit
import FirebaseAuth
import FirebaseFirestore

struct NearbyMember {
    let id: String
    let name: String
    let shopCount: Int
    let connection: FriendConnection?
    let viewerDiscoverable: Bool
    let memberDiscoverable: Bool
}

@MainActor
protocol NearbyMemberProviding {
    func load(memberID: String, viewer: String) async throws -> NearbyMember
    func enableDiscovery(viewer: String) async throws
    func request(viewer: String, memberID: String) async throws
}

/// Reads public leaderboard data and connection status only. No private profile or rating queries.
@MainActor
final class NearbyMemberService: NearbyMemberProviding {
    private let db = Firestore.firestore()
    private let friends = FriendsService()

    func load(memberID: String, viewer: String) async throws -> NearbyMember {
        guard Auth.auth().currentUser?.uid == viewer, memberID != viewer else { throw LeaderboardError.signedOut }
        let snapshot = try await db.collection("nearbyProfiles").document(memberID).getDocument(source: .server)
        guard let data = snapshot.data(), let name = data["name"] as? String,
              let count = data["shopCount"] as? Int else { throw NearbyMemberError.unavailable }
        let links = try await friends.connectionsForUser(viewer)
        let ownDirectory = try await db.collection("friendDirectory").document(viewer).getDocument(source: .server)
        let otherDirectory = try await db.collection("friendDirectory").document(memberID).getDocument(source: .server)
        guard Auth.auth().currentUser?.uid == viewer else { throw LeaderboardError.signedOut }
        return NearbyMember(id: memberID, name: name, shopCount: count,
                            connection: links.first { $0.otherUser(than: viewer) == memberID },
                            viewerDiscoverable: ownDirectory.exists, memberDiscoverable: otherDirectory.exists)
    }

    func enableDiscovery(viewer: String) async throws {
        guard Auth.auth().currentUser?.uid == viewer else { throw LeaderboardError.signedOut }
        try await friends.setDiscoverable(true, for: viewer)
    }

    func request(viewer: String, memberID: String) async throws {
        guard Auth.auth().currentUser?.uid == viewer, viewer != memberID else { throw LeaderboardError.signedOut }
        try await friends.request(from: viewer, to: memberID)
    }
}

private enum NearbyMemberError: Error { case unavailable }

/// A limited public profile; accepted friendships unlock the existing full friend profile.
final class NearbyMemberViewController: UIViewController {
    private let memberID: String
    private let service: NearbyMemberProviding
    private let currentUserID: () -> String?
    private let nameLabel = UILabel()
    private let countLabel = UILabel()
    private let statusLabel = UILabel()
    private let actionButton = UIButton(type: .system)
    private let retryButton = UIButton(type: .system)
    private var member: NearbyMember?
    private var loadedViewer: String?
    private var busy = false

    init(entry: LeaderboardEntry, service: NearbyMemberProviding? = nil,
         currentUserID: @escaping () -> String? = { Auth.auth().currentUser?.uid }) {
        memberID = entry.id
        self.service = service ?? NearbyMemberService()
        self.currentUserID = currentUserID
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("Use init(entry:)") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .blendCream
        let back = UIButton(type: .system)
        back.setTitle(" Rankings", for: .normal)
        back.setImage(UIImage(systemName: "chevron.left"), for: .normal)
        back.tintColor = .blendEspresso
        back.contentHorizontalAlignment = .leading
        back.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        back.addTarget(self, action: #selector(backTapped(_:)), for: .touchUpInside)
        let heading = label("Public profile", style: .caption1)
        style(nameLabel, .largeTitle)
        nameLabel.accessibilityTraits = .header
        nameLabel.accessibilityIdentifier = "nearbyMemberName"
        style(countLabel, .title3)
        countLabel.accessibilityIdentifier = "nearbyMemberCount"
        style(statusLabel, .subheadline)
        statusLabel.textColor = .blendMuted
        let privacy = label("Only their public name and café count are shown here. Reviews, bio, and photos are available after you become friends.", style: .body)
        var config = UIButton.Configuration.filled()
        config.baseBackgroundColor = .blendEspresso
        config.baseForegroundColor = .white
        config.cornerStyle = .large
        actionButton.configuration = config
        actionButton.accessibilityIdentifier = "nearbyMemberAction"
        actionButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true
        actionButton.addTarget(self, action: #selector(performAction), for: .touchUpInside)
        retryButton.setTitle("Refresh profile", for: .normal)
        retryButton.tintColor = .blendEspresso
        retryButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        retryButton.addTarget(self, action: #selector(reload), for: .touchUpInside)
        let stack = UIStackView(arrangedSubviews: [back, heading, nameLabel, countLabel, privacy, statusLabel, actionButton, retryButton])
        stack.axis = .vertical
        stack.spacing = 18
        stack.translatesAutoresizingMaskIntoConstraints = false
        let scroll = UIScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)
        view.addSubview(scroll)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 12),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -24),
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -20),
            stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -40)
        ])
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        reload()
    }

    @objc private func reload() {
        guard !busy else { return }
        guard let viewer = currentUserID() else {
            member = nil
            render(message: "Sign in to view this member.")
            return
        }
        busy = true
        render(message: "Loading public profile…")
        Task { [weak self] in
            guard let self else { return }
            do {
                let loaded = try await self.service.load(memberID: self.memberID, viewer: viewer)
                guard self.currentUserID() == viewer else { self.clearAfterAccountChange(); return }
                self.member = loaded
                self.loadedViewer = viewer
                self.busy = false
                self.render()
            } catch {
                guard self.currentUserID() == viewer else { self.clearAfterAccountChange(); return }
                self.member = nil
                self.busy = false
                self.render(message: "This profile couldn't be loaded. The member may have left nearby rankings. Try refreshing.")
            }
        }
    }

    private func render(message: String? = nil) {
        nameLabel.text = member?.name
        countLabel.text = member.map { "\($0.shopCount) \($0.shopCount == 1 ? "café" : "cafés") rated" }
        statusLabel.text = message
        statusLabel.isHidden = message == nil
        retryButton.isEnabled = !busy
        actionButton.isHidden = member == nil
        actionButton.isEnabled = !busy
        actionButton.configuration?.showsActivityIndicator = busy
        guard let member else { return }
        if member.connection?.status == .accepted {
            actionButton.configuration?.title = "View friend's profile"
        } else if let connection = member.connection {
            actionButton.configuration?.title = connection.sender == currentUserID() ? "Request sent" : "Request received"
            actionButton.isEnabled = false
            statusLabel.text = "Manage this request in Friends."
            statusLabel.isHidden = false
        } else if !member.memberDiscoverable {
            actionButton.configuration?.title = "Friend requests unavailable"
            actionButton.isEnabled = false
            statusLabel.text = "This member hasn't enabled friend discovery."
            statusLabel.isHidden = false
        } else {
            actionButton.configuration?.title = member.viewerDiscoverable ? "Add friend" : "Enable friend discovery"
        }
    }

    @objc private func performAction() {
        guard !busy, let member, let viewer = currentUserID(), loadedViewer == viewer else { reload(); return }
        if let connection = member.connection {
            guard connection.status == .accepted else { return }
            navigationController?.pushViewController(FriendProfileViewController(connection: connection, user: viewer), animated: true)
        } else if !member.viewerDiscoverable {
            let alert = UIAlertController(title: "Enable friend discovery?", message: "Your name and username will become searchable by signed-in Blend members. You can disable discovery in Friends.", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
            alert.addAction(UIAlertAction(title: "Enable discovery", style: .default) { [weak self] _ in
                self?.change(viewer: viewer, enableDiscovery: true)
            })
            present(alert, animated: true)
        } else if member.memberDiscoverable {
            change(viewer: viewer, enableDiscovery: false)
        }
    }

    private func change(viewer: String, enableDiscovery: Bool) {
        guard !busy, currentUserID() == viewer else { return }
        busy = true
        render()
        Task { [weak self] in
            guard let self else { return }
            do {
                if enableDiscovery { try await self.service.enableDiscovery(viewer: viewer) }
                else { try await self.service.request(viewer: viewer, memberID: self.memberID) }
                guard self.currentUserID() == viewer else { self.clearAfterAccountChange(); return }
                self.busy = false
                self.reload()
            } catch {
                guard self.currentUserID() == viewer else { self.clearAfterAccountChange(); return }
                self.busy = false
                self.render(message: "Couldn't update the friend request. Refresh the profile and try again.")
            }
        }
    }

    private func clearAfterAccountChange() {
        busy = false
        member = nil
        loadedViewer = nil
        render(message: "Your account changed. Reopen this profile.")
    }

    private func label(_ text: String, style: UIFont.TextStyle) -> UILabel {
        let result = UILabel()
        self.style(result, style)
        result.text = text
        return result
    }

    private func style(_ label: UILabel, _ style: UIFont.TextStyle) {
        label.font = .preferredFont(forTextStyle: style)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = .blendInk
        label.numberOfLines = 0
    }
}
