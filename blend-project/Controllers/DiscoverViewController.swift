import FirebaseAuth
import FirebaseFirestore
import MapKit
import UIKit

/// Discover home: one café picked for your coffee preferences and a few of the closest cafés.
/// It looks only at the nearest handful of cafés (one Apple Maps request, a few rating totals),
/// so it opens quickly. The search bar and "See all" open the full list and map.
final class DiscoverViewController: UIViewController {
    /// How many of the closest cafés are scored for the pick, and how many are listed under Near you.
    static let scoredCount = 10
    static let nearCount = 3

    private let db = Firestore.firestore()
    private let searchService = CafeSearchService()
    private let shopService = ShopService()
    private var area: CafeSearchArea?
    private var cafes: [NearbyCafe] = []
    private var summaries: [String: ShopSummary] = [:]
    private var picks: [TastePick] = []
    private var hasPreferences = false
    private var requestID = UUID()
    private var loadTask: Task<Void, Never>?
    private var loading = false
    private var failed = false

    private let locationButton = UIButton(type: .system)
    private let pickContainer = UIStackView()
    private let preferencesButton = UIButton(type: .system)
    private let pickSeeAll = UIButton(type: .system)
    private let nearContainer = UIStackView()
    private let nearSection = UIStackView()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .blendCream

        let title = UILabel()
        title.text = "Discover"
        title.font = UIFontMetrics(forTextStyle: .largeTitle).scaledFont(for: .systemFont(ofSize: 34, weight: .bold))
        title.adjustsFontForContentSizeCategory = true
        title.textColor = .blendInk
        title.accessibilityTraits = .header
        title.setContentHuggingPriority(.required, for: .horizontal)
        title.setContentCompressionResistancePriority(.required, for: .horizontal)

        var chip = UIButton.Configuration.plain()
        chip.image = UIImage(systemName: "mappin.and.ellipse",
                             withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .semibold))
        chip.imagePadding = 6
        chip.baseForegroundColor = .blendInk
        chip.titleLineBreakMode = .byTruncatingTail
        chip.contentInsets = NSDirectionalEdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12)
        chip.background.backgroundColor = .blendCard
        chip.background.strokeColor = .blendLine
        chip.background.strokeWidth = 1
        chip.background.cornerRadius = 10
        locationButton.configuration = chip
        locationButton.accessibilityIdentifier = "locationAndRadius"
        locationButton.addTarget(self, action: #selector(editLocation), for: .touchUpInside)
        locationButton.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let header = UIStackView(arrangedSubviews: [title, UIView(), locationButton])
        header.alignment = .center
        header.spacing = 12

        var searchStyle = UIButton.Configuration.plain()
        searchStyle.title = "Search coffee shops"
        searchStyle.image = UIImage(systemName: "magnifyingglass",
                                    withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .medium))
        searchStyle.imagePadding = 10
        searchStyle.baseForegroundColor = .blendMuted
        searchStyle.contentInsets = NSDirectionalEdgeInsets(top: 14, leading: 14, bottom: 14, trailing: 14)
        searchStyle.background.backgroundColor = .blendCard
        searchStyle.background.strokeColor = .blendLine
        searchStyle.background.strokeWidth = 1
        searchStyle.background.cornerRadius = 10
        let search = UIButton(configuration: searchStyle)
        search.contentHorizontalAlignment = .leading
        search.accessibilityLabel = "Search coffee shops"
        search.accessibilityIdentifier = "coffeeShopSearch"
        search.addAction(UIAction { [weak self] _ in
            self?.navigationController?.pushViewController(CafeSearchViewController(focusSearch: true), animated: true)
        }, for: .touchUpInside)

        pickContainer.axis = .vertical
        pickContainer.spacing = 10
        var prefsStyle = UIButton.Configuration.tinted()
        prefsStyle.title = "Set your coffee preferences for better picks"
        prefsStyle.image = UIImage(systemName: "slider.horizontal.3")
        prefsStyle.imagePadding = 8
        prefsStyle.baseBackgroundColor = .blendLatte
        prefsStyle.baseForegroundColor = .blendEspresso
        prefsStyle.cornerStyle = .large
        preferencesButton.configuration = prefsStyle
        preferencesButton.isHidden = true
        preferencesButton.addAction(UIAction { [weak self] _ in
            self?.navigationController?.pushViewController(CoffeePreferencesViewController(), animated: true)
        }, for: .touchUpInside)
        pickSeeAll.addAction(UIAction { [weak self] _ in self?.showAllPicks() }, for: .touchUpInside)
        let pickSection = section("Picked for your taste", seeAll: pickSeeAll, content: [pickContainer, preferencesButton])

        nearContainer.axis = .vertical
        nearContainer.spacing = 10
        let nearSeeAll = UIButton(type: .system)
        nearSeeAll.addAction(UIAction { [weak self] _ in
            self?.navigationController?.pushViewController(CafeSearchViewController(), animated: true)
        }, for: .touchUpInside)
        let near = section("Near you", seeAll: nearSeeAll, content: [nearContainer])
        nearSection.addArrangedSubview(near)

        let stack = UIStackView(arrangedSubviews: [header, search, pickSection, nearSection])
        stack.axis = .vertical
        stack.spacing = 22
        stack.setCustomSpacing(16, after: header)
        stack.translatesAutoresizingMaskIntoConstraints = false
        let scroll = UIScrollView()
        scroll.alwaysBounceVertical = true
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.refreshControl = UIRefreshControl(frame: .zero, primaryAction: UIAction { [weak self, weak scroll] _ in
            self?.loadCafes()
            scroll?.refreshControl?.endRefreshing()
        })
        scroll.addSubview(stack)
        view.addSubview(scroll)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 16),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -24),
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -16),
            stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -32),
        ])

        NotificationCenter.default.addObserver(self, selector: #selector(preferencesChanged),
                                               name: .coffeePreferencesChanged, object: nil)
        area = CafeSearchArea.saved()
        updateLocationButton()
        loadCafes()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // The full list can change the location; a rating can change which cafés are new to you.
        let saved = CafeSearchArea.saved()
        if let saved, !saved.matches(area) {
            area = saved
            updateLocationButton()
            loadCafes()
        } else if !cafes.isEmpty {
            rerank()
        }
    }

    // MARK: - Loading

    @objc private func preferencesChanged() { rerank() }

    private func loadCafes() {
        loadTask?.cancel()
        searchService.cancel()
        guard let area else {
            cafes = []
            picks = []
            render()
            return
        }
        let id = UUID()
        requestID = id
        loading = true
        failed = false
        render()
        loadTask = Task { [weak self] in
            guard let self else { return }
            do {
                // One nearby request is enough for the closest few; fall back to a text search if it's empty.
                let nearby = try? await self.searchService.items(center: area.coordinate, radius: area.radiusMeters)
                var found = NearbyCafe.filtered(nearby ?? [], in: area)
                if found.isEmpty {
                    found = NearbyCafe.filtered(try await self.searchService.items(in: CafeSearchTile.covering(area).rect), in: area)
                }
                let closest = Array(found.prefix(Self.scoredCount))
                let summaries = await self.shopService.summaries(for: closest.map { CafeIdentity.shopID(for: $0.mapItem) })
                guard !Task.isCancelled, self.requestID == id else { return }
                self.cafes = closest
                self.summaries = summaries
                self.loading = false
                self.rerank()
            } catch {
                guard !Task.isCancelled, self.requestID == id else { return }
                self.loading = false
                self.failed = true
                self.render()
            }
        }
    }

    /// Scores the loaded cafés again with your latest preferences and ratings. No café search.
    private func rerank() {
        let id = requestID
        Task { [weak self] in
            guard let self else { return }
            var weights = BlendScore.defaultWeights
            var custom = false
            var rated = Set<String>()
            if let uid = Auth.auth().currentUser?.uid {
                if let saved = try? await CoffeePreferenceService().load(user: uid) {
                    weights = saved.weights
                    custom = true
                } else if UserDefaults.standard.bool(forKey: "coffeePreferencesSaved-\(uid)") {
                    custom = true // Saved, just unreadable offline: don't nag. Defaults score until it loads.
                }
                rated = await self.ratedShopIDs(uid)
            }
            guard self.requestID == id else { return }
            self.hasPreferences = custom
            self.picks = TastePicker.rank(self.cafes, shopID: { CafeIdentity.shopID(for: $0.mapItem) },
                                          summaries: self.summaries, weights: weights, ratedByYou: rated)
            self.render()
        }
    }

    /// Cafés you've rated, from ratings already on this device.
    private func ratedShopIDs(_ uid: String) async -> Set<String> {
        guard let snapshot = try? await db.collection("ratings").whereField("userId", isEqualTo: uid)
            .getDocuments(source: .cache) else { return [] }
        return Set(snapshot.documents.compactMap {
            $0.data()["userId"] as? String == uid ? $0.data()["shopId"] as? String : nil
        })
    }

    // MARK: - Rendering

    private func render() {
        pickContainer.arrangedSubviews.forEach { $0.removeFromSuperview() }
        nearContainer.arrangedSubviews.forEach { $0.removeFromSuperview() }
        pickSeeAll.isHidden = picks.count < 2
        preferencesButton.isHidden = hasPreferences || area == nil || picks.isEmpty
        nearSection.isHidden = area == nil

        guard area != nil else {
            pickContainer.addArrangedSubview(message(
                "Choose a location to see cafés picked for your taste.", action: "Choose location",
                handler: { [weak self] in self?.editLocation() }))
            return
        }
        if loading {
            pickContainer.addArrangedSubview(message("Finding coffee shops near you…", spinner: true))
            for _ in 0..<Self.nearCount { nearContainer.addArrangedSubview(placeholderRow()) }
            return
        }
        if failed {
            pickContainer.addArrangedSubview(message("Couldn't load coffee shops. Check your connection.",
                                                     action: "Try again", handler: { [weak self] in self?.loadCafes() }))
            nearSection.isHidden = true
            return
        }
        if let pick = picks.first {
            pickContainer.addArrangedSubview(pickCard(pick))
        } else if cafes.isEmpty {
            pickContainer.addArrangedSubview(message("No coffee shops found here. Try another location or a larger radius.",
                                                     action: "Change location", handler: { [weak self] in self?.editLocation() }))
        } else {
            pickContainer.addArrangedSubview(message(
                "Nobody has rated the cafés closest to you yet. Rate one you've been to and picks will start showing up."))
        }
        nearSection.isHidden = cafes.isEmpty
        for cafe in cafes.prefix(Self.nearCount) {
            nearContainer.addArrangedSubview(nearRow(cafe))
        }
    }

    private func pickCard(_ pick: TastePick) -> UIView {
        let card = TapCard { [weak self] in self?.showDetails(pick.cafe) }

        let photo = UIImageView()
        photo.backgroundColor = .blendPlaceholder
        photo.contentMode = .scaleAspectFill
        photo.clipsToBounds = true
        photo.heightAnchor.constraint(equalToConstant: 130).isActive = true
        let cup = UIImageView(image: UIImage(systemName: "cup.and.saucer.fill",
                                             withConfiguration: UIImage.SymbolConfiguration(pointSize: 30)))
        cup.tintColor = .blendMuted.withAlphaComponent(0.5)
        cup.translatesAutoresizingMaskIntoConstraints = false
        photo.addSubview(cup)
        let badge = PaddedLabel()
        badge.horizontalPadding = 10
        badge.verticalPadding = 6
        badge.text = "\(pick.matchPercent)% match"
        badge.font = UIFontMetrics(forTextStyle: .footnote).scaledFont(for: .systemFont(ofSize: 13, weight: .bold))
        badge.adjustsFontForContentSizeCategory = true
        badge.textColor = .white
        badge.backgroundColor = .blendEspresso
        badge.layer.cornerRadius = 6
        badge.clipsToBounds = true
        badge.translatesAutoresizingMaskIntoConstraints = false
        photo.addSubview(badge)
        NSLayoutConstraint.activate([
            cup.centerXAnchor.constraint(equalTo: photo.centerXAnchor),
            cup.centerYAnchor.constraint(equalTo: photo.centerYAnchor),
            badge.topAnchor.constraint(equalTo: photo.topAnchor, constant: 12),
            badge.leadingAnchor.constraint(equalTo: photo.leadingAnchor, constant: 12),
        ])
        loadSnapshot(for: pick.cafe, into: photo, hiding: cup, size: CGSize(width: 600, height: 260))

        let name = label(pick.cafe.mapItem.name ?? "Coffee shop", size: 22, weight: .bold, color: .blendInk)
        name.numberOfLines = 2
        var details = [place(of: pick.cafe), pick.cafe.distanceText].compactMap { $0 }
        if let key = pick.reasonKey, let title = CoffeePreferences.titles[key] {
            details.append("because you value \(title.lowercased())")
        }
        let detail = label(details.joined(separator: " · "), size: 13, weight: .regular, color: .blendMuted)
        detail.numberOfLines = 2
        let text = UIStackView(arrangedSubviews: [name, detail])
        text.axis = .vertical
        text.spacing = 4
        let score = scoreLabel(pick.fit, size: 18)
        let row = UIStackView(arrangedSubviews: [text, score])
        row.alignment = .center
        row.spacing = 12
        row.isLayoutMarginsRelativeArrangement = true
        row.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 14, leading: 16, bottom: 16, trailing: 16)

        let stack = UIStackView(arrangedSubviews: [photo, row])
        stack.axis = .vertical
        card.embed(stack)
        card.accessibilityIdentifier = "tastePick"
        card.accessibilityLabel = "\(pick.cafe.mapItem.name ?? "Coffee shop"), \(pick.matchPercent) percent match"
        card.accessibilityValue = (details + [String(format: "%.1f stars for you", pick.fit)]).joined(separator: ", ")
        return card
    }

    private func nearRow(_ cafe: NearbyCafe) -> UIView {
        let card = TapCard { [weak self] in self?.showDetails(cafe) }
        let thumb = UIImageView()
        thumb.backgroundColor = .blendPlaceholder
        thumb.contentMode = .scaleAspectFill
        thumb.clipsToBounds = true
        thumb.layer.cornerRadius = 8
        thumb.layer.cornerCurve = .continuous
        NSLayoutConstraint.activate([thumb.widthAnchor.constraint(equalToConstant: 64),
                                     thumb.heightAnchor.constraint(equalToConstant: 64)])
        let cup = UIImageView(image: UIImage(systemName: "cup.and.saucer.fill"))
        cup.tintColor = .blendMuted.withAlphaComponent(0.5)
        cup.translatesAutoresizingMaskIntoConstraints = false
        thumb.addSubview(cup)
        NSLayoutConstraint.activate([cup.centerXAnchor.constraint(equalTo: thumb.centerXAnchor),
                                     cup.centerYAnchor.constraint(equalTo: thumb.centerYAnchor)])
        loadSnapshot(for: cafe, into: thumb, hiding: cup, size: CGSize(width: 160, height: 160))

        let name = label(cafe.mapItem.name ?? "Coffee shop", size: 17, weight: .bold, color: .blendInk)
        name.numberOfLines = 2
        let detailText = [cafe.distanceText, place(of: cafe)].compactMap { $0 }.joined(separator: " · ")
        let detail = label(detailText, size: 13, weight: .regular, color: .blendMuted)
        let text = UIStackView(arrangedSubviews: [name, detail])
        text.axis = .vertical
        text.spacing = 3
        let community = summaries[CafeIdentity.shopID(for: cafe.mapItem)]
        let score: UILabel
        if let value = community?.weightedScore, community?.count ?? 0 > 0 {
            score = scoreLabel(value, size: 16)
        } else {
            score = label("New", size: 13, weight: .semibold, color: .blendMuted)
        }
        score.setContentCompressionResistancePriority(.required, for: .horizontal)
        score.setContentHuggingPriority(.required, for: .horizontal)
        let row = UIStackView(arrangedSubviews: [thumb, text, score])
        row.alignment = .center
        row.spacing = 14
        row.isLayoutMarginsRelativeArrangement = true
        row.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 16)
        card.embed(row)
        card.accessibilityLabel = cafe.mapItem.name ?? "Coffee shop"
        card.accessibilityValue = [detailText, community?.weightedScore.map { String(format: "%.1f stars", $0) } ?? "Not rated yet"]
            .joined(separator: ", ")
        return card
    }

    private func placeholderRow() -> UIView {
        let box = UIView()
        box.backgroundColor = .blendCard
        box.cornerRadius = 12
        box.borderWidth = 1
        box.borderColor = .blendLine
        box.heightAnchor.constraint(equalToConstant: 88).isActive = true
        box.isAccessibilityElement = false
        return box
    }

    private func message(_ text: String, spinner: Bool = false, action: String? = nil,
                         handler: (() -> Void)? = nil) -> UIView {
        let body = label(text, size: 15, weight: .regular, color: .blendMuted)
        body.numberOfLines = 0
        body.textAlignment = .center
        let stack = UIStackView(arrangedSubviews: [body])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 12
        if spinner {
            let indicator = UIActivityIndicatorView(style: .medium)
            indicator.startAnimating()
            stack.insertArrangedSubview(indicator, at: 0)
        }
        if let action, let handler {
            var style = UIButton.Configuration.filled()
            style.title = action
            style.baseBackgroundColor = .blendEspresso
            style.baseForegroundColor = .white
            style.cornerStyle = .large
            stack.addArrangedSubview(UIButton(configuration: style, primaryAction: UIAction { _ in handler() }))
        }
        stack.isLayoutMarginsRelativeArrangement = true
        stack.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 28, leading: 20, bottom: 28, trailing: 20)
        let box = UIView()
        box.backgroundColor = .blendCard
        box.cornerRadius = 12
        box.borderWidth = 1
        box.borderColor = .blendLine
        stack.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: box.topAnchor),
            stack.bottomAnchor.constraint(equalTo: box.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: box.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: box.trailingAnchor),
        ])
        return box
    }

    private func section(_ title: String, seeAll: UIButton, content: [UIView]) -> UIStackView {
        let heading = label(title, size: 19, weight: .bold, color: .blendInk)
        heading.accessibilityTraits = .header
        var style = UIButton.Configuration.plain()
        style.title = "See all"
        style.baseForegroundColor = .blendInk
        style.contentInsets = NSDirectionalEdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 0)
        style.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer {
            var attributes = $0
            attributes.font = UIFontMetrics(forTextStyle: .subheadline).scaledFont(for: .systemFont(ofSize: 15, weight: .medium))
            return attributes
        }
        seeAll.configuration = style
        seeAll.accessibilityLabel = "See all, \(title)"
        seeAll.setContentHuggingPriority(.required, for: .horizontal)
        let row = UIStackView(arrangedSubviews: [heading, seeAll])
        row.alignment = .center
        let stack = UIStackView(arrangedSubviews: [row] + content)
        stack.axis = .vertical
        stack.spacing = 10
        return stack
    }

    private func scoreLabel(_ value: Double, size: CGFloat) -> UILabel {
        let text = NSMutableAttributedString(string: "★ ", attributes: [
            .font: UIFont.systemFont(ofSize: size * 0.8, weight: .semibold), .foregroundColor: UIColor.blendMuted,
        ])
        text.append(NSAttributedString(string: String(format: "%.1f", value), attributes: [
            .font: UIFont.systemFont(ofSize: size, weight: .bold), .foregroundColor: UIColor.blendInk,
        ]))
        let label = UILabel()
        label.attributedText = text
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        label.setContentHuggingPriority(.required, for: .horizontal)
        return label
    }

    private func label(_ text: String, size: CGFloat, weight: UIFont.Weight, color: UIColor) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = UIFontMetrics.default.scaledFont(for: .systemFont(ofSize: size, weight: weight))
        label.adjustsFontForContentSizeCategory = true
        label.textColor = color
        return label
    }

    /// The street (or city) shown beside the distance.
    private func place(of cafe: NearbyCafe) -> String? {
        let street = cafe.mapItem.address?.shortAddress?.split(separator: ",").first.map(String.init)
        return street ?? cafe.mapItem.addressRepresentations?.cityName
    }

    private func loadSnapshot(for cafe: NearbyCafe, into imageView: UIImageView, hiding placeholder: UIView, size: CGSize) {
        Task { [weak imageView, weak placeholder] in
            guard let image = await CafeSnapshotLoader.shared.image(for: cafe, size: size) else { return }
            imageView?.image = image
            placeholder?.isHidden = true
        }
    }

    private func updateLocationButton() {
        let title = area?.summary ?? "Choose location"
        locationButton.configuration?.attributedTitle = AttributedString(title, attributes: AttributeContainer([
            .font: UIFontMetrics(forTextStyle: .subheadline).scaledFont(for: .systemFont(ofSize: 14, weight: .semibold)),
        ]))
        locationButton.accessibilityLabel = "Location: \(title)"
    }

    // MARK: - Navigation

    @objc private func editLocation() {
        let picker = LocationPickerViewController(area: area)
        picker.onSelect = { [weak self] area in
            guard let self else { return }
            area.save()
            self.area = area
            self.updateLocationButton()
            self.loadCafes()
        }
        present(UINavigationController(rootViewController: picker), animated: true)
    }

    private func showDetails(_ cafe: NearbyCafe) {
        navigationController?.pushViewController(CafeDetailViewController(cafe: cafe), animated: true)
    }

    private func showAllPicks() {
        let list = TastePicksViewController(picks: picks)
        list.onSelect = { [weak self] cafe in self?.showDetails(cafe) }
        navigationController?.pushViewController(list, animated: true)
    }
}

/// A bordered card that highlights while pressed and runs an action on tap.
final class TapCard: UIControl {
    private let action: () -> Void

    init(action: @escaping () -> Void) {
        self.action = action
        super.init(frame: .zero)
        backgroundColor = .blendCard
        cornerRadius = 12
        borderWidth = 1
        borderColor = .blendLine
        clipsToBounds = true
        isAccessibilityElement = true
        accessibilityTraits = .button
        addAction(UIAction { [weak self] _ in self?.action() }, for: .touchUpInside)
    }

    required init?(coder: NSCoder) { fatalError("Use init(action:)") }

    func embed(_ content: UIView) {
        content.isUserInteractionEnabled = false
        content.translatesAutoresizingMaskIntoConstraints = false
        addSubview(content)
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: topAnchor),
            content.bottomAnchor.constraint(equalTo: bottomAnchor),
            content.leadingAnchor.constraint(equalTo: leadingAnchor),
            content.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
    }

    override var isHighlighted: Bool {
        didSet { alpha = isHighlighted ? 0.7 : 1 }
    }
}
