import FirebaseAuth
import UIKit

final class BlendViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {
    private let service: FriendBlendProviding
    private let currentUserID: () -> String?
    private let preferencesPrompt = UIStackView()
    private let table = UITableView(frame: .zero, style: .plain)
    private let status = UILabel()
    private let blendButton = UIButton(type: .system)
    private var friends: [FriendProfile] = []
    private var selected: String?
    private var user: String?
    private var request = UUID()
    private var busy = false

    init(service: FriendBlendProviding? = nil, currentUserID: (() -> String?)? = nil) {
        self.service = service ?? FriendBlendService()
        self.currentUserID = currentUserID ?? { Auth.auth().currentUser?.uid }
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("Use init(service:currentUserID:)") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .blendCream
        let title = UILabel()
        title.text = "Blend"
        title.font = .preferredFont(forTextStyle: .largeTitle).withBold()
        title.adjustsFontForContentSizeCategory = true
        title.textColor = .blendInk
        title.accessibilityTraits = .header
        let logo = VennView()
        NSLayoutConstraint.activate([
            logo.widthAnchor.constraint(equalToConstant: 85),
            logo.heightAnchor.constraint(equalToConstant: 55)
        ])
        logo.isAccessibilityElement = false
        let header = UIStackView(arrangedSubviews: [title, logo])
        header.alignment = .center
        status.font = .preferredFont(forTextStyle: .subheadline)
        status.adjustsFontForContentSizeCategory = true
        status.textColor = .blendMuted
        status.numberOfLines = 0
        table.backgroundColor = .clear
        table.separatorStyle = .none
        table.dataSource = self
        table.delegate = self
        table.rowHeight = UITableView.automaticDimension
        table.estimatedRowHeight = 76
        table.accessibilityIdentifier = "blendFriendList"
        var config = UIButton.Configuration.filled()
        config.title = "Pick a friend"
        config.baseBackgroundColor = .blendEspresso
        config.baseForegroundColor = .blendCard
        config.cornerStyle = .large
        blendButton.configuration = config
        blendButton.accessibilityIdentifier = "createFriendBlend"
        blendButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 50).isActive = true
        blendButton.addTarget(self, action: #selector(createBlend), for: .touchUpInside)
        let openFriends = UIButton(type: .system)
        openFriends.setTitle("Open Friends", for: .normal)
        openFriends.tintColor = .blendEspresso
        openFriends.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        openFriends.addAction(UIAction { [weak self] _ in
            (self?.tabBarController as? MainTabBarController)?.openFriends()
        }, for: .touchUpInside)
        let note = UILabel()
        note.text = "Uses saved ratings. Connect once to load both people’s coffee priorities."
        note.font = .preferredFont(forTextStyle: .footnote)
        note.adjustsFontForContentSizeCategory = true
        note.numberOfLines = 0
        note.textColor = .blendMuted
        let personalize = UIButton(type: .system)
        personalize.setTitle("Set preferences", for: .normal)
        personalize.tintColor = .blendEspresso
        personalize.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        personalize.accessibilityIdentifier = "personalizeBlend"
        personalize.addAction(UIAction { [weak self] _ in
            self?.navigationController?.pushViewController(CoffeePreferencesViewController(), animated: true)
        }, for: .touchUpInside)
        let notNow = UIButton(type: .system)
        notNow.setTitle("Not now", for: .normal)
        notNow.tintColor = .blendMuted
        notNow.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        notNow.addAction(UIAction { [weak self] _ in
            guard let self, let uid = self.currentUserID() else { return }
            UserDefaults.standard.set(true, forKey: "coffeePreferencesPromptSeen-\(uid)")
            self.preferencesPrompt.isHidden = true
        }, for: .touchUpInside)
        preferencesPrompt.addArrangedSubview(personalize)
        preferencesPrompt.addArrangedSubview(notNow)
        preferencesPrompt.distribution = .fillEqually
        preferencesPrompt.spacing = 8
        let stack = UIStackView(arrangedSubviews: [header, preferencesPrompt, status, table, blendButton, openFriends, note])
        stack.axis = .vertical
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 16),
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
            stack.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -16)
        ])
        updateSelection()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        let uid = currentUserID()
        preferencesPrompt.isHidden = uid.map {
            UserDefaults.standard.bool(forKey: "coffeePreferencesPromptSeen-\($0)") || UserDefaults.standard.bool(forKey: "coffeePreferencesSaved-\($0)")
        } ?? true
        if user != uid { friends = []; selected = nil; user = uid }
        request = UUID()
        let id = request
        guard let uid else {
            status.text = "Sign in and add a friend to make a Blend."
            updateSelection()
            return
        }
        busy = true
        status.text = "Loading saved friends…"
        updateSelection()
        Task { [weak self] in
            guard let self else { return }
            do {
                let friends = try await self.service.availableFriends(for: uid)
                guard self.request == id, self.currentUserID() == uid else { return }
                self.friends = friends
                if !friends.contains(where: { $0.id == self.selected }) { self.selected = nil }
                self.status.text = friends.isEmpty
                    ? "No accepted friends saved here yet. Open Friends and refresh, then come back."
                    : "Pick a friend to find cafés you could both enjoy."
            } catch {
                guard self.request == id else { return }
                self.status.text = "Couldn't read saved friends. Open Friends and refresh, then return."
            }
            guard self.request == id else { return }
            self.busy = false
            self.updateSelection()
            self.table.reloadData()
        }
    }

    private func updateSelection() {
        let friend = friends.first { $0.id == selected }
        blendButton.isEnabled = friend != nil && !busy && user != nil
        blendButton.configuration?.title = busy ? "Preparing…" : friend.map { "Blend with " + $0.name } ?? "Pick a friend"
        table.isUserInteractionEnabled = !busy
    }

    @objc private func createBlend() {
        guard !busy, let uid = user, currentUserID() == uid,
              let friend = friends.first(where: { $0.id == selected }) else { return }
        busy = true
        updateSelection()
        let id = request
        Task { [weak self] in
            guard let self else { return }
            do {
                let blend = try await self.service.blend(with: friend, for: uid)
                guard self.request == id, self.currentUserID() == uid else { return }
                UserDefaults.standard.set(Date(), forKey: "lastBlend-\(uid)-\(friend.id)")
                UserDefaults.standard.set(true, forKey: "coffeePreferencesPromptSeen-\(uid)")
                self.navigationController?.pushViewController(
                    BlendResultViewController(friend: friend, blend: blend), animated: true)
            } catch {
                guard self.request == id else { return }
                self.status.text = "Couldn't create this Blend. Connect to load both people's priorities and refresh your friends and ratings, then try again."
            }
            self.busy = false
            self.updateSelection()
        }
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { friends.count }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let friend = friends[indexPath.row]
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        var content = cell.defaultContentConfiguration()
        content.text = friend.name
        content.textProperties.font = .preferredFont(forTextStyle: .headline)
        content.textProperties.color = .blendInk
        content.textProperties.numberOfLines = 0
        if let uid = user, let date = UserDefaults.standard.object(forKey: "lastBlend-\(uid)-\(friend.id)") as? Date {
            content.secondaryText = "@\(friend.username) · Last blended \(date.formatted(date: .abbreviated, time: .omitted))"
        } else {
            content.secondaryText = "@\(friend.username)"
        }
        content.secondaryTextProperties.color = .blendMuted
        content.secondaryTextProperties.numberOfLines = 0
        content.image = UIImage(systemName: friend.id == selected ? "checkmark.circle.fill" : "circle")
        content.imageProperties.tintColor = .blendMocha
        cell.contentConfiguration = content
        cell.backgroundColor = .blendCard
        cell.accessibilityTraits = friend.id == selected ? [.button, .selected] : .button
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        selected = friends[indexPath.row].id
        table.reloadData()
        updateSelection()
    }
}

private extension UIFont {
    func withBold() -> UIFont {
        UIFont(descriptor: fontDescriptor.withSymbolicTraits(.traitBold) ?? fontDescriptor, size: pointSize)
    }
}
