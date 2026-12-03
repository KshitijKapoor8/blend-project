import FirebaseAuth
import UIKit

/// An accepted friend's profile: photo, bio, taste averages, ratings, and an Unfriend button.
final class FriendProfileViewController: UIViewController {
    private let connection: FriendConnection
    private let friend: FriendProfile
    private let service = FriendsService()
    private let feed = FeedService()

    private let avatar = AvatarLabel()
    private let photo = UIImageView()
    private let bio = UILabel()
    private let shopsCount = UILabel()
    private let status = UILabel()
    private let taste = UIStackView()
    private let ratingsList = UIStackView()
    private let unfriendButton = UIButton(type: .system)
    private let refresh = UIRefreshControl()
    private var loading = false

    init(connection: FriendConnection, user: String) {
        self.connection = connection
        friend = connection.otherProfile(than: user)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("Use init(connection:user:)") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .blendCream
        buildLayout()
        reload()
    }

    // MARK: - Layout

    private func buildLayout() {
        let back = UIButton(type: .system)
        back.setTitle(" Friends", for: .normal)
        back.setImage(UIImage(systemName: "chevron.left"), for: .normal)
        back.tintColor = .blendEspresso
        back.contentHorizontalAlignment = .leading
        back.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        back.addTarget(self, action: #selector(backTapped(_:)), for: .touchUpInside)

        avatar.text = friend.initials
        avatar.font = .systemFont(ofSize: 26, weight: .semibold)
        avatar.textAlignment = .center
        avatar.textColor = .blendInk
        avatar.backgroundColor = .blendLatte
        avatar.isAccessibilityElement = false
        photo.contentMode = .scaleAspectFill
        photo.translatesAutoresizingMaskIntoConstraints = false
        avatar.addSubview(photo)
        NSLayoutConstraint.activate([
            avatar.widthAnchor.constraint(equalToConstant: 80),
            avatar.heightAnchor.constraint(equalToConstant: 80),
            photo.topAnchor.constraint(equalTo: avatar.topAnchor),
            photo.bottomAnchor.constraint(equalTo: avatar.bottomAnchor),
            photo.leadingAnchor.constraint(equalTo: avatar.leadingAnchor),
            photo.trailingAnchor.constraint(equalTo: avatar.trailingAnchor)
        ])

        let name = label(friend.name, style: .title2)
        name.accessibilityTraits = .header
        style(bio, .body)
        bio.isHidden = true
        style(shopsCount, .subheadline, color: .blendMuted)
        shopsCount.isHidden = true
        let names = vertical([name, label("@\(friend.username)", style: .subheadline, color: .blendMuted), shopsCount],
                             spacing: 2)
        let header = UIStackView(arrangedSubviews: [avatar, names])
        header.spacing = 16
        header.alignment = .center

        style(status, .subheadline, color: .blendMuted)
        status.accessibilityTraits = .updatesFrequently

        taste.axis = .vertical
        taste.spacing = 12
        ratingsList.axis = .vertical
        ratingsList.spacing = 12

        unfriendButton.setTitle("Unfriend", for: .normal)
        unfriendButton.titleLabel?.font = .preferredFont(forTextStyle: .headline)
        unfriendButton.titleLabel?.adjustsFontForContentSizeCategory = true
        unfriendButton.tintColor = .blendDanger
        unfriendButton.backgroundColor = .blendCard
        unfriendButton.borderColor = .blendDanger
        unfriendButton.borderWidth = 1
        unfriendButton.cornerRadius = 12
        unfriendButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true
        unfriendButton.addTarget(self, action: #selector(confirmUnfriend), for: .touchUpInside)

        let stack = vertical([back, header, bio, unfriendButton, status, taste, ratingsList], spacing: 18)
        stack.translatesAutoresizingMaskIntoConstraints = false
        let scroll = UIScrollView()
        scroll.alwaysBounceVertical = true
        scroll.refreshControl = refresh
        refresh.addTarget(self, action: #selector(reload), for: .valueChanged)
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

    // MARK: - Loading

    @objc private func reload() {
        guard !loading else { return }
        guard Auth.auth().currentUser != nil else {
            refresh.endRefreshing()
            return
        }
        loading = true
        status.text = "Loading profile…"
        status.isHidden = false
        Task { [weak self] in
            await self?.load()
        }
    }

    private func load() async {
        // Bio and ratings load separately, so one failing doesn't hide the other.
        async let detailsRequest = service.sharedProfile(of: friend.id)
        async let ratingsRequest = feed.ratings(by: friend.id)
        // The bio and photo are optional: if they're missing or can't be read, leave them out.
        if let details = try? await detailsRequest {
            let text = details.bio.trimmingCharacters(in: .whitespacesAndNewlines)
            bio.text = text
            bio.isHidden = text.isEmpty
            photo.image = nil
            if let url = details.photoURL {
                Task { [weak self] in
                    let image = await FeedImageLoader.shared.image(for: url)
                    self?.photo.image = image
                }
            }
        }
        do {
            show(try await ratingsRequest)
            status.text = nil
        } catch {
            status.text = "Couldn't load \(friend.name)'s ratings. Pull down to try again."
        }
        status.isHidden = status.text == nil
        loading = false
        refresh.endRefreshing()
    }

    private func show(_ ratings: [FeedRating]) {
        shopsCount.text = ratings.count == 1 ? "1 café rated" : "\(ratings.count) cafés rated"
        shopsCount.isHidden = false

        taste.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let rows = TasteProfile.categories.compactMap { category in
            TasteProfile.average(of: category.key, in: ratings.map(\.categories)).map { tasteRow(category.name, $0) }
        }
        if !rows.isEmpty {
            taste.addArrangedSubview(sectionTitle("Taste"))
            taste.addArrangedSubview(label("Average of \(friend.name)'s ratings", style: .footnote, color: .blendMuted))
            taste.addArrangedSubview(card(vertical(rows, spacing: 14)))
        }
        taste.isHidden = rows.isEmpty

        ratingsList.arrangedSubviews.forEach { $0.removeFromSuperview() }
        ratingsList.addArrangedSubview(sectionTitle("Ratings"))
        if ratings.isEmpty {
            ratingsList.addArrangedSubview(label("No ratings yet.", style: .body, color: .blendMuted))
        }
        for rating in ratings { ratingsList.addArrangedSubview(ratingCard(rating)) }
    }

    // MARK: - Unfriend

    @objc private func confirmUnfriend() {
        let alert = UIAlertController(title: "Unfriend \(friend.name)?",
                                      message: "You won't see each other's profiles or ratings anymore.",
                                      preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        alert.addAction(UIAlertAction(title: "Unfriend", style: .destructive) { [weak self] _ in
            self?.unfriend()
        })
        present(alert, animated: true)
    }

    private func unfriend() {
        unfriendButton.isEnabled = false
        Task { [weak self] in
            guard let self else { return }
            do {
                try await self.service.remove(self.connection)
                // Only leave if this page is still the one on screen.
                if self.navigationController?.topViewController === self {
                    self.navigationController?.popViewController(animated: true)
                }
            } catch {
                self.unfriendButton.isEnabled = true
                self.showMessage("Couldn't unfriend \(self.friend.name)", "Check your connection and try again.")
            }
        }
    }

    // MARK: - Pieces

    private func tasteRow(_ name: String, _ value: Double) -> UIView {
        let title = label(name, style: .subheadline)
        title.widthAnchor.constraint(equalToConstant: 120).isActive = true
        let bar = UIProgressView(progressViewStyle: .default)
        bar.progress = Float(value / 5)
        bar.progressTintColor = .blendMocha
        bar.trackTintColor = .blendHighlight
        let score = label(String(format: "%.1f", value), style: .subheadline)
        score.setContentHuggingPriority(.required, for: .horizontal)
        score.setContentCompressionResistancePriority(.required, for: .horizontal)
        let row = UIStackView(arrangedSubviews: [title, bar, score])
        row.spacing = 10
        row.alignment = .center
        row.isAccessibilityElement = true
        row.accessibilityLabel = "\(name), \(String(format: "%.1f", value)) out of 5"
        return row
    }

    private func ratingCard(_ rating: FeedRating) -> UIView {
        let score = String(format: "%.1f", rating.score)
        let date = rating.updatedAt.formatted(date: .abbreviated, time: .omitted)
        let lines = [label(rating.shopName, style: .headline),
                     label("★ \(score) · \(date)", style: .subheadline, color: .blendMocha)]
        if !rating.comment.isEmpty {
            let comment = label("“\(rating.comment)”", style: .subheadline)
            comment.numberOfLines = 3
            return tappable(card(vertical(lines + [comment], spacing: 6)), rating, "Rated \(score), \(date). \(rating.comment)")
        }
        return tappable(card(vertical(lines, spacing: 6)), rating, "Rated \(score), \(date)")
    }

    private func tappable(_ card: UIView, _ rating: FeedRating, _ summary: String) -> UIView {
        let open = UIButton(type: .custom, primaryAction: UIAction { [weak self] _ in self?.open(rating) })
        open.accessibilityLabel = rating.shopName
        open.accessibilityValue = summary
        open.accessibilityHint = "Opens the full review"
        open.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(open)
        NSLayoutConstraint.activate([
            open.topAnchor.constraint(equalTo: card.topAnchor),
            open.bottomAnchor.constraint(equalTo: card.bottomAnchor),
            open.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            open.trailingAnchor.constraint(equalTo: card.trailingAnchor)
        ])
        card.accessibilityElements = [open]
        return card
    }

    private func open(_ rating: FeedRating) {
        var data: [String: Any] = [
            "shopName": rating.shopName, "score": rating.score, "comment": rating.comment,
            "ratings": rating.categories.filter { $0.value > 0 }
        ]
        data["photoURL"] = rating.photoURL?.absoluteString
        let page = SavedRatingViewController(rating: data, updatedAt: rating.updatedAt, author: friend.name)
        navigationController?.pushViewController(page, animated: true)
    }

    private func sectionTitle(_ text: String) -> UILabel {
        let title = label(text, style: .title3)
        title.accessibilityTraits = .header
        return title
    }

    private func card(_ content: UIView) -> UIView {
        let card = UIView()
        card.backgroundColor = .blendCard
        card.cornerRadius = 12
        card.borderWidth = 1
        card.borderColor = .blendLine
        content.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(content)
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: card.topAnchor, constant: 14),
            content.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 14),
            content.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -14),
            content.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -14)
        ])
        return card
    }

    private func vertical(_ views: [UIView], spacing: CGFloat) -> UIStackView {
        let stack = UIStackView(arrangedSubviews: views)
        stack.axis = .vertical
        stack.spacing = spacing
        return stack
    }

    private func label(_ text: String, style textStyle: UIFont.TextStyle, color: UIColor = .blendInk) -> UILabel {
        let label = UILabel()
        label.text = text
        style(label, textStyle, color: color)
        return label
    }

    private func style(_ label: UILabel, _ textStyle: UIFont.TextStyle, color: UIColor = .blendInk) {
        label.font = .preferredFont(forTextStyle: textStyle)
        label.adjustsFontForContentSizeCategory = true
        label.numberOfLines = 0
        label.textColor = color
    }
}
