import UIKit

final class BlendResultViewController: UIViewController {
    private let friend: FriendProfile
    private let blend: FriendBlend

    init(friend: FriendProfile, blend: FriendBlend) {
        self.friend = friend
        self.blend = blend
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("Use init(friend:blend:)") }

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
        let title = label("You + " + friend.name, style: .title1)
        title.accessibilityTraits = .header
        let diagram = VennView()
        diagram.heightAnchor.constraint(equalToConstant: 200).isActive = true
        diagram.isAccessibilityElement = true
        diagram.accessibilityLabel = blend.matchPercent.map { "\($0) percent taste match" } ?? "Not enough shared ratings for a taste match"
        let percent = label(blend.matchPercent.map { "\($0)%" } ?? "—", style: .largeTitle)
        percent.numberOfLines = 1
        percent.adjustsFontSizeToFitWidth = true
        percent.minimumScaleFactor = 0.4
        percent.textAlignment = .center
        percent.textColor = .white
        let caption = label("taste match", style: .caption1)
        caption.numberOfLines = 1
        caption.adjustsFontSizeToFitWidth = true
        caption.minimumScaleFactor = 0.5
        caption.textAlignment = .center
        caption.textColor = .white
        let match = UIStackView(arrangedSubviews: [percent, caption])
        match.axis = .vertical
        match.spacing = 2
        match.translatesAutoresizingMaskIntoConstraints = false
        diagram.addSubview(match)
        NSLayoutConstraint.activate([
            match.widthAnchor.constraint(lessThanOrEqualTo: diagram.widthAnchor, multiplier: 0.65),
            match.centerXAnchor.constraint(equalTo: diagram.centerXAnchor),
            match.centerYAnchor.constraint(equalTo: diagram.centerYAnchor)
        ])
        let basis = label(blend.sharedCafeCount == 0
            ? "Rate some of the same cafés to calculate a match."
            : "Based on \(blend.sharedCafeCount) shared \(blend.sharedCafeCount == 1 ? "café" : "cafés") saved on this device.",
            style: .subheadline)
        let heading = label("BEST SPOTS FOR YOU TWO", style: .headline)
        heading.accessibilityTraits = .header
        var items: [UIView] = [back, title, diagram, basis, heading]
        if blend.spots.isEmpty {
            items.append(label("Not enough saved ratings yet. Shared cafés appear first; estimates need at least three rated cafés per person. Refresh Profile and Feed, then try again.",
                               style: .body))
        }
        for (index, spot) in blend.spots.prefix(10).enumerated() {
            let name = label("\(index + 1). \(spot.shopName)", style: .headline)
            let scores = label(
                String(format: "Together %.1f / 5\nYou %.1f%@ · %@ %.1f%@",
                       spot.jointScore, spot.yourScore, spot.yourScoreEstimated ? " (estimated)" : "",
                       friend.name, spot.friendScore, spot.friendScoreEstimated ? " (estimated)" : ""), style: .subheadline)
            func miles(_ value: Double?) -> String {
                value.map { String(format: "~%.1f mi", $0) } ?? "distance unavailable"
            }
            let distances = label("You: \(miles(spot.yourDistanceMiles)) · \(friend.name): \(miles(spot.friendDistanceMiles))", style: .subheadline)
            distances.accessibilityIdentifier = "blendSpotDistances-\(index)"
            let content = UIStackView(arrangedSubviews: [name, scores, distances])
            content.axis = .vertical
            content.spacing = 8
            content.isLayoutMarginsRelativeArrangement = true
            content.layoutMargins = UIEdgeInsets(top: 16, left: 16, bottom: 16, right: 16)
            content.backgroundColor = .blendCard
            content.layer.cornerRadius = 12
            content.layer.borderWidth = index == 0 ? 2 : 1
            content.layer.borderColor = (index == 0 ? UIColor.blendMocha : UIColor.blendLine).cgColor
            items.append(content)
        }
        if !blend.spots.isEmpty {
            items.append(label("Distances are approximate straight-line miles from your Discover location and your friend's recently shared Nearby location. They aren't walking or driving distances. Missing distances need café coordinates and a recent shared location saved on this device.", style: .footnote))
        }
        items.append(label("Scores use product 40%, atmosphere 25%, service 15%, seating 10%, location 10%, with equal weight for both people. Match compares category scores at shared cafés. Estimates adjust for how each person usually rates each category; they are not guaranteed preferences.",
                           style: .footnote))
        let share = UIButton(type: .system)
        var config = UIButton.Configuration.filled()
        config.title = "Share this Blend"
        config.image = UIImage(systemName: "square.and.arrow.up")
        config.imagePadding = 8
        config.baseBackgroundColor = .blendEspresso
        config.baseForegroundColor = .blendCard
        share.configuration = config
        share.heightAnchor.constraint(greaterThanOrEqualToConstant: 50).isActive = true
        share.isEnabled = !blend.spots.isEmpty
        share.addTarget(self, action: #selector(shareBlend(_:)), for: .touchUpInside)
        items.append(share)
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
        label.textColor = style == .footnote ? .blendMuted : .blendInk
        return label
    }

    @objc private func shareBlend(_ sender: UIButton) {
        let lines = blend.spots.prefix(3).map { String(format: "%@: %.1f / 5 together", $0.shopName, $0.jointScore) }
        let text = (["Our Blend: You + \(friend.name)"] + lines).joined(separator: "\n")
        let sheet = UIActivityViewController(activityItems: [text], applicationActivities: nil)
        sheet.popoverPresentationController?.sourceView = sender
        sheet.popoverPresentationController?.sourceRect = sender.bounds
        present(sheet, animated: true)
    }
}
