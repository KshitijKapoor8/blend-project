import UIKit
import FirebaseAuth

/// A read-only view of a rating already loaded by Profile or a friend's profile.
final class SavedRatingViewController: UIViewController {
    private let rating: [String: Any]
    private let updatedAt: Date?
    private let ratingID: String?
    /// The friend who wrote it; nil for the signed-in user's own rating.
    private let author: String?

    init(rating: [String: Any], updatedAt: Date?, ratingID: String? = nil, author: String? = nil) {
        self.rating = rating
        self.updatedAt = updatedAt
        self.ratingID = ratingID
        self.author = author
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("Use init(rating:updatedAt:)") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .blendCream

        let back = UIButton(type: .system)
        back.setTitle(" Back", for: .normal)
        back.setImage(UIImage(systemName: "chevron.left"), for: .normal)
        back.tintColor = .blendEspresso
        back.contentHorizontalAlignment = .leading
        back.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        back.addTarget(self, action: #selector(backTapped(_:)), for: .touchUpInside)

        let heading = label(rating["shopName"] as? String ?? "Coffee shop", style: .title1)
        heading.accessibilityTraits = .header
        let owner = author.map { "\($0)’s" } ?? "Your"
        let score: String
        if let value = BlendScore.savedRatingScore(rating) {
            score = "\(owner) rating: " + String(format: "%.1f / 5", value)
        } else {
            score = "\(owner) rating: Not recorded"
        }
        let scores = UIStackView()
        scores.axis = .vertical
        scores.spacing = 14
        let categories = rating["ratings"] as? [String: Any] ?? [:]
        for (key, name) in [("product", "Coffee & drinks"), ("vibe", "Atmosphere"),
                            ("service", "Service"), ("seating", "Seating"), ("location", "Location")] {
            let value = (categories[key] as? NSNumber)?.doubleValue
            let text = value.flatMap { value -> String? in
                guard value.isFinite, (0...5).contains(value) else { return nil }
                return String(format: "%g / 5", value)
            } ?? "Not recorded"
            scores.addArrangedSubview(label("\(name): \(text)", style: .body))
        }

        let commentHeading = label("\(owner) comment", style: .headline)
        commentHeading.accessibilityTraits = .header
        let comment = rating["comment"] as? String ?? ""
        let commentLabel = label(comment.isEmpty ? "No comment added." : comment, style: .body)
        commentLabel.accessibilityIdentifier = "savedRatingComment"

        var items: [UIView] = [back, label(author.map { "BLEND · \($0.uppercased())’S REVIEW" } ?? "BLEND · YOUR SAVED REVIEW", style: .caption1),
                               heading, label(score, style: .headline), scores, commentHeading, commentLabel]
        if let updatedAt {
            items.append(label("Last updated " + updatedAt.formatted(date: .abbreviated, time: .shortened),
                               style: .footnote))
        }
        let friendPhoto = UIImageView()
        if author != nil {
            if let value = rating["photoURL"] as? String, let url = URL(string: value) {
                friendPhoto.contentMode = .scaleAspectFit
                friendPhoto.heightAnchor.constraint(equalToConstant: 220).isActive = true
                friendPhoto.isAccessibilityElement = true
                friendPhoto.accessibilityLabel = "\(owner) review photo"
                friendPhoto.isHidden = true
                items.append(friendPhoto)
                Task {
                    friendPhoto.image = await FeedImageLoader.shared.image(for: url)
                    friendPhoto.isHidden = friendPhoto.image == nil
                }
            }
        } else if let image = CachedCafePhoto.image(for: rating["photoURL"] as? String) {
            let photo = UIImageView(image: image)
            photo.contentMode = .scaleAspectFit
            photo.clipsToBounds = true
            photo.layer.cornerRadius = 12
            photo.heightAnchor.constraint(equalToConstant: 220).isActive = true
            photo.isAccessibilityElement = true
            photo.accessibilityLabel = "Your saved review photo"
            items += [label("Your photo", style: .headline), photo]
        } else if let photo = rating["photoURL"] as? String, !photo.isEmpty {
            items.append(label("Your photo isn’t saved on this device. No additional download was started.",
                               style: .footnote))
        }

        if ratingID != nil {
            let comments = UIButton(type: .system)
            var config = UIButton.Configuration.tinted()
            config.title = "Read or reply to comments"
            config.image = UIImage(systemName: "bubble.left")
            config.imagePadding = 8
            config.baseBackgroundColor = .blendLatte
            config.baseForegroundColor = .blendEspresso
            comments.configuration = config
            comments.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
            comments.addTarget(self, action: #selector(openComments), for: .touchUpInside)
            items.append(comments)
        }

        let stack = UIStackView(arrangedSubviews: items)
        stack.axis = .vertical
        stack.spacing = 20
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

    @objc private func openComments() {
        guard let ratingID, let uid = Auth.auth().currentUser?.uid,
              rating["userId"] as? String == uid else { return }
        let thread = FeedCommentsViewController(ratingID: ratingID, ownerID: uid, viewer: uid, names: [:])
        present(UINavigationController(rootViewController: thread), animated: true)
    }

    private func label(_ text: String, style: UIFont.TextStyle) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = .preferredFont(forTextStyle: style)
        label.adjustsFontForContentSizeCategory = true
        label.numberOfLines = 0
        label.textColor = style == .footnote || style == .caption1 ? .blendMuted : .blendInk
        return label
    }
}
