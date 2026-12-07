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
        percent.font = .monospacedDigitSystemFont(ofSize: 26, weight: .bold)
        percent.adjustsFontForContentSizeCategory = false
        percent.numberOfLines = 1
        percent.adjustsFontSizeToFitWidth = true
        percent.minimumScaleFactor = 0.4
        percent.textAlignment = .center
        percent.textColor = .white
        let caption = label("taste match", style: .caption1)
        caption.font = .systemFont(ofSize: 10, weight: .semibold)
        caption.adjustsFontForContentSizeCategory = false
        caption.numberOfLines = 1
        caption.adjustsFontSizeToFitWidth = true
        caption.minimumScaleFactor = 0.5
        caption.textAlignment = .center
        caption.textColor = .white
        let match = UIStackView(arrangedSubviews: [percent, caption])
        match.axis = .vertical
        match.spacing = 1
        match.translatesAutoresizingMaskIntoConstraints = false
        diagram.addSubview(match)
        // Text stays inside the middle of the 40%-diameter circle overlap.
        let preferredWidth = match.widthAnchor.constraint(equalToConstant: 68)
        preferredWidth.priority = .init(999)
        NSLayoutConstraint.activate([
            preferredWidth,
            match.widthAnchor.constraint(lessThanOrEqualTo: diagram.heightAnchor, multiplier: 0.34),
            match.widthAnchor.constraint(lessThanOrEqualTo: diagram.widthAnchor, multiplier: 0.2125),
            match.centerXAnchor.constraint(equalTo: diagram.centerXAnchor),
            match.centerYAnchor.constraint(equalTo: diagram.centerYAnchor)
        ])
        let basis = label(blend.sharedCafeCount == 0
            ? "Rate some of the same cafés to calculate a match."
            : "Based on \(blend.sharedCafeCount) shared \(blend.sharedCafeCount == 1 ? "café" : "cafés").",
            style: .subheadline)
        let heading = label("BEST SPOTS FOR YOU TWO", style: .headline)
        heading.accessibilityTraits = .header
        let about = UIButton(type: .system)
        about.setImage(UIImage(systemName: "info.circle"), for: .normal)
        about.tintColor = .blendEspresso
        about.accessibilityLabel = "How Blend works"
        about.widthAnchor.constraint(equalToConstant: 44).isActive = true
        about.heightAnchor.constraint(equalToConstant: 44).isActive = true
        about.addTarget(self, action: #selector(showAbout), for: .touchUpInside)
        let backRow = UIStackView(arrangedSubviews: [back, UIView(), about])
        var items: [UIView] = [backRow, title, diagram, basis, heading]
        if blend.recommendationsForYou.isEmpty {
            items.append(label("No recommendations yet. Your friend needs at least one café rating to suggest a shared favorite or somewhere new to you.",
                               style: .body))
        }
        for (index, spot) in blend.recommendationsForYou.prefix(10).enumerated() {
            let name = label("\(index + 1). \(spot.shopName)", style: .headline)
            let scores = label(
                String(format: "Together %.1f / 5\nYour fit %.1f%@ · %@’s fit %.1f%@",
                       spot.jointScore, spot.yourScore, spot.yourScoreEstimated ? " (estimated)" : "",
                       friend.name, spot.friendScore, spot.friendScoreEstimated ? " (estimated)" : ""), style: .subheadline)
            func miles(_ value: Double?) -> String {
                value.map { String(format: "~%.1f mi", $0) } ?? "distance unavailable"
            }
            let distances = label("You: \(miles(spot.yourDistanceMiles)) · \(friend.name): \(miles(spot.friendDistanceMiles))", style: .subheadline)
            distances.accessibilityIdentifier = "blendSpotDistances-\(index)"
            let visitText = spot.yourScoreEstimated ? "New to you" : "Both rated"
            let visit = label(visitText, style: .caption1)
            visit.textColor = .blendMocha
            visit.accessibilityIdentifier = "blendSpotVisit-\(index)"
            let content = UIStackView(arrangedSubviews: [name, visit, scores, distances])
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
        let share = UIButton(type: .system)
        var config = UIButton.Configuration.filled()
        config.title = "Share this Blend"
        config.image = UIImage(systemName: "square.and.arrow.up")
        config.imagePadding = 8
        config.baseBackgroundColor = .blendEspresso
        config.baseForegroundColor = .blendCard
        share.configuration = config
        share.heightAnchor.constraint(greaterThanOrEqualToConstant: 50).isActive = true
        share.isEnabled = !blend.recommendationsForYou.isEmpty
        share.addTarget(self, action: #selector(shareBlend(_:)), for: .touchUpInside)
        let lastContent = items.last
        items.append(share)
        let stack = UIStackView(arrangedSubviews: items)
        stack.axis = .vertical
        stack.spacing = 12
        stack.setCustomSpacing(8, after: backRow)
        stack.setCustomSpacing(16, after: title)
        stack.setCustomSpacing(8, after: diagram)
        stack.setCustomSpacing(24, after: basis)
        stack.setCustomSpacing(12, after: heading)
        if let lastContent { stack.setCustomSpacing(24, after: lastContent) }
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

    @objc private func showAbout() {
        showMessage("How Blend works", "Your survey states which categories matter to you. Shared cafés use each person’s own ratings. For a café only one person has rated, we estimate the other person’s fit from those category ratings and their priorities. With at least three rated cafés each, we also adjust for their usual rating patterns. Both people count equally. Taste match compares shared reviews; it is not a scientific compatibility measure. A limited history can bias the results.")
    }

    @objc private func shareBlend(_ sender: UIButton) {
        let lines = blend.recommendationsForYou.prefix(3).map { String(format: "%@: %.1f / 5 together", $0.shopName, $0.jointScore) }
        let text = (["Our Blend: You + \(friend.name)"] + lines).joined(separator: "\n")
        let sheet = UIActivityViewController(activityItems: [text], applicationActivities: nil)
        sheet.popoverPresentationController?.sourceView = sender
        sheet.popoverPresentationController?.sourceRect = sender.bounds
        present(sheet, animated: true)
    }
}
