import UIKit

/// Friends' ratings of one café: their average, then each friend's rating. Uses ratings the café page already loaded.
final class FriendRatingsViewController: UIViewController {
    private let shopName: String
    private let ratings: ShopService.FriendsRatings

    init(shopName: String, ratings: ShopService.FriendsRatings) {
        self.shopName = shopName
        self.ratings = ratings
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("Use init(shopName:ratings:)") }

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

        let title = label("Friends’ ratings", .title1)
        title.accessibilityTraits = .header
        let average = RatingSummaryCard(title: "Friends’ average")
        average.show(ratings.summary, person: "friend", people: "friends")

        let cards = ratings.entries.sorted { $0.rating.updatedAt > $1.rating.updatedAt }.map(entryCard)
        let stack = UIStackView(arrangedSubviews: [back, title, label(shopName, .subheadline, color: .blendMuted), average] + cards)
        stack.axis = .vertical
        stack.spacing = 14
        stack.setCustomSpacing(2, after: title)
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

    private func entryCard(_ entry: ShopService.FriendsRatings.Entry) -> UIView {
        let rating = entry.rating
        let score = String(format: "%.1f", rating.score)
        let date = rating.updatedAt.formatted(date: .abbreviated, time: .omitted)
        var lines = [label(entry.friend.name, .headline), label("★ \(score) / 5 · \(date)", .subheadline, color: .blendMocha)]
        if !rating.comment.isEmpty {
            let comment = label("“\(rating.comment)”", .subheadline)
            comment.numberOfLines = 3
            lines.append(comment)
        }
        let content = UIStackView(arrangedSubviews: lines)
        content.axis = .vertical
        content.spacing = 6
        let open = UIButton(type: .custom, primaryAction: UIAction { [weak self] _ in
            let page = SavedRatingViewController(rating: rating.reviewData, updatedAt: rating.updatedAt, author: entry.friend.name)
            self?.navigationController?.pushViewController(page, animated: true)
        })
        open.accessibilityLabel = entry.friend.name
        open.accessibilityValue = "Rated \(score) out of 5, \(date). \(rating.comment)"
        open.accessibilityHint = "Opens the full review"

        let card = UIView()
        card.backgroundColor = .blendCard
        card.cornerRadius = 18
        card.borderWidth = 1
        card.borderColor = .blendLine
        for (view, inset) in [(content, 16), (open, 0)] as [(UIView, CGFloat)] {
            view.translatesAutoresizingMaskIntoConstraints = false
            card.addSubview(view)
            NSLayoutConstraint.activate([
                view.topAnchor.constraint(equalTo: card.topAnchor, constant: inset),
                view.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -inset),
                view.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: inset),
                view.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -inset)
            ])
        }
        card.accessibilityElements = [open]
        return card
    }

    private func label(_ text: String, _ style: UIFont.TextStyle, color: UIColor = .blendInk) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = .preferredFont(forTextStyle: style)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = color
        label.numberOfLines = 0
        return label
    }
}
