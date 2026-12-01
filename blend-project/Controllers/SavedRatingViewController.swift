import UIKit

/// A read-only view of the exact rating snapshot already loaded by Profile.
final class SavedRatingViewController: UIViewController {
    private let rating: [String: Any]
    private let updatedAt: Date?

    init(rating: [String: Any], updatedAt: Date?) {
        self.rating = rating
        self.updatedAt = updatedAt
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
        let score: String
        if let value = (rating["score"] as? NSNumber)?.doubleValue, value.isFinite, (0...5).contains(value) {
            score = String(format: "Your rating: %.1f / 5", value)
        } else {
            score = "Your rating: Not recorded"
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

        let commentHeading = label("Your comment", style: .headline)
        commentHeading.accessibilityTraits = .header
        let comment = rating["comment"] as? String ?? ""
        let commentLabel = label(comment.isEmpty ? "No comment added." : comment, style: .body)
        commentLabel.accessibilityIdentifier = "savedRatingComment"

        var items: [UIView] = [back, label("BLEND · YOUR SAVED REVIEW", style: .caption1),
                               heading, label(score, style: .headline), scores, commentHeading, commentLabel]
        if let updatedAt {
            items.append(label("Last updated " + updatedAt.formatted(date: .abbreviated, time: .shortened),
                               style: .footnote))
        }
        if let image = CachedCafePhoto.image(for: rating["photoURL"] as? String) {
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
