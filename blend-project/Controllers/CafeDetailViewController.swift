import FirebaseAuth
import FirebaseFirestore
import MapKit
import UIKit

/// A coffee shop's page, opened from Discover (map pin or list row), with a Rate button.
final class CafeDetailViewController: UIViewController {
    private let cafe: NearbyCafe
    private let db = Firestore.firestore()
    private let savedPhoto = UIImageView()
    private let rateButton = UIButton(type: .system)
    private let ratingLabel = UILabel()
    private let visitsLabel = UILabel()
    private let friendsLabel = UILabel()
    private let personalCard = UIView()
    private lazy var visitButton = secondaryButton("Log visit", symbol: "plus.circle", action: #selector(logVisitTapped))
    private var categoryRows: [String: (UILabel, UIProgressView)] = [:]

    init(cafe: NearbyCafe) {
        self.cafe = cafe
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("Use init(cafe:)") }

    /// Stable id used in the "<uid>_<shopId>" rating document id.
    static func shopId(for item: MKMapItem) -> String {
        CafeIdentity.shopID(for: item)
    }

    private var shopName: String { cafe.mapItem.name ?? "Coffee shop" }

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

        let identity = UILabel()
        identity.text = "☕  BLEND · CAFÉ NOTES"
        identity.font = .systemFont(ofSize: 12, weight: .semibold)
        identity.textColor = .blendMocha
        identity.numberOfLines = 0

        let title = UILabel()
        title.text = shopName
        let titleFont = UIFont.systemFont(ofSize: 32, weight: .bold)
        title.font = UIFontMetrics(forTextStyle: .largeTitle).scaledFont(
            for: UIFont(descriptor: titleFont.fontDescriptor.withDesign(.serif) ?? titleFont.fontDescriptor, size: 32)
        )
        title.adjustsFontForContentSizeCategory = true
        title.textColor = .blendInk
        title.numberOfLines = 0
        title.accessibilityTraits = .header

        let item = cafe.mapItem
        let details = UILabel()
        details.text = [cafe.distanceText + " away", item.address?.fullAddress].compactMap { $0 }.joined(separator: "\n")
        details.font = .preferredFont(forTextStyle: .subheadline)
        details.adjustsFontForContentSizeCategory = true
        details.textColor = .blendMuted
        details.numberOfLines = 0

        let preview = MKMapView()
        preview.isUserInteractionEnabled = false
        preview.pointOfInterestFilter = .excludingAll
        preview.layer.cornerRadius = 12
        preview.clipsToBounds = true
        preview.heightAnchor.constraint(equalToConstant: 160).isActive = true
        let pin = MKPointAnnotation()
        pin.coordinate = item.location.coordinate
        preview.addAnnotation(pin)
        preview.setRegion(MKCoordinateRegion(center: pin.coordinate, latitudinalMeters: 500, longitudinalMeters: 500), animated: false)
        preview.accessibilityElementsHidden = true

        for label in [ratingLabel, visitsLabel, friendsLabel] {
            label.font = .preferredFont(forTextStyle: .body)
            label.adjustsFontForContentSizeCategory = true
            label.textColor = .blendInk
            label.numberOfLines = 0
        }
        friendsLabel.font = .preferredFont(forTextStyle: .headline)
        friendsLabel.textColor = .blendMocha
        friendsLabel.isHidden = true

        let personal = UIStackView(arrangedSubviews: [sectionHeading("Your café profile"), ratingLabel, visitsLabel])
        personal.axis = .vertical
        personal.spacing = 12
        for (key, name) in [("product", "Coffee & drinks"), ("vibe", "Atmosphere"),
                            ("service", "Service"), ("seating", "Seating"), ("location", "Location")] {
            let nameLabel = UILabel()
            nameLabel.text = name
            nameLabel.font = .preferredFont(forTextStyle: .subheadline)
            nameLabel.adjustsFontForContentSizeCategory = true
            nameLabel.numberOfLines = 0
            nameLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            nameLabel.textColor = .blendInk
            let value = UILabel()
            value.text = "—"
            value.font = .preferredFont(forTextStyle: .subheadline)
            value.adjustsFontForContentSizeCategory = true
            value.textColor = .blendMocha
            value.setContentCompressionResistancePriority(.required, for: .horizontal)
            let line = UIStackView(arrangedSubviews: [nameLabel, value])
            line.distribution = .equalSpacing
            line.spacing = 12
            let progress = UIProgressView(progressViewStyle: .bar)
            progress.progressTintColor = .blendMocha
            progress.trackTintColor = .blendLatte
            progress.isAccessibilityElement = false
            let category = UIStackView(arrangedSubviews: [line, progress])
            category.axis = .vertical
            category.spacing = 6
            category.isAccessibilityElement = true
            category.accessibilityLabel = name
            category.accessibilityValue = "Not rated"
            personal.addArrangedSubview(category)
            categoryRows[key] = (value, progress)
        }

        var rateConfig = UIButton.Configuration.filled()
        rateConfig.title = "Rate this café"
        rateConfig.image = UIImage(systemName: "cup.and.saucer.fill")
        rateConfig.imagePadding = 8
        rateConfig.baseBackgroundColor = .blendEspresso
        rateConfig.baseForegroundColor = .white
        rateConfig.cornerStyle = .large
        rateButton.configuration = rateConfig
        rateButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 50).isActive = true
        rateButton.addTarget(self, action: #selector(rateTapped), for: .touchUpInside)

        savedPhoto.contentMode = .scaleAspectFill
        savedPhoto.clipsToBounds = true
        savedPhoto.layer.cornerRadius = 12
        savedPhoto.isAccessibilityElement = true
        savedPhoto.accessibilityLabel = "Your saved café photo"
        savedPhoto.isHidden = true
        let photoHeight = savedPhoto.heightAnchor.constraint(equalToConstant: 180)
        photoHeight.priority = .defaultHigh
        photoHeight.isActive = true
        let moreDetails = secondaryButton("More place details", symbol: "info.circle",
                                          action: #selector(placeDetailsTapped))
        let directions = secondaryButton("Walking directions", symbol: "figure.walk", action: #selector(directionsTapped))
        let openMaps = secondaryButton("Open in Apple Maps", symbol: "map", action: #selector(openMapsTapped))
        var actions: [UIView] = [moreDetails, directions, openMaps]
        if item.phoneNumber?.isEmpty == false {
            actions.append(secondaryButton("Call", symbol: "phone", action: #selector(callTapped)))
        }
        if item.url != nil {
            actions.append(secondaryButton("Website", symbol: "safari", action: #selector(websiteTapped)))
        }

        fillCard(personalCard, with: personal, background: .blendCard)
        let rateRow = UIStackView(arrangedSubviews: [rateButton, visitButton])
        rateRow.spacing = 10
        rateRow.distribution = .fillEqually
        personalCard.isHidden = true
        visitButton.isHidden = true
        // Keep logistics below the café's personal notes.
        let visit = UIStackView(arrangedSubviews: [sectionHeading("Plan your visit"), preview] + actions)
        visit.axis = .vertical
        visit.spacing = 10
        let stack = UIStackView(arrangedSubviews: [back, identity, title, details, friendsLabel, personalCard, rateRow,
                                                  savedPhoto, card(visit, background: .blendCard)])
        stack.axis = .vertical
        stack.spacing = 20
        stack.setCustomSpacing(8, after: back)
        stack.setCustomSpacing(8, after: identity)
        stack.setCustomSpacing(8, after: title)
        stack.translatesAutoresizingMaskIntoConstraints = false

        let scroll = UIScrollView()
        scroll.alwaysBounceVertical = true
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)
        view.addSubview(scroll)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 8),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -24),
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -20),
            stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -40),
        ])
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        loadFriendsAverage()
        loadOwnRating() // Refreshes after returning from the Rate screen.
    }

    private func secondaryButton(_ title: String, symbol: String, action: Selector) -> UIButton {
        var config = UIButton.Configuration.tinted()
        config.title = title
        config.image = UIImage(systemName: symbol)
        config.imagePadding = 8
        config.baseBackgroundColor = .blendLatte
        config.baseForegroundColor = .blendEspresso
        config.cornerStyle = .large
        let button = UIButton(configuration: config)
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 44).isActive = true
        button.addTarget(self, action: action, for: .touchUpInside)
        return button
    }

    private func sectionHeading(_ text: String) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = .preferredFont(forTextStyle: .headline)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = .blendInk
        label.numberOfLines = 0
        label.accessibilityTraits = .header
        return label
    }

    private func card(_ content: UIView, background: UIColor) -> UIView {
        let container = UIView()
        fillCard(container, with: content, background: background)
        return container
    }

    private func fillCard(_ container: UIView, with content: UIView, background: UIColor) {
        container.backgroundColor = background
        container.layer.cornerRadius = 18
        container.layer.cornerCurve = .continuous
        container.layer.borderWidth = 1
        container.layer.borderColor = UIColor.blendLine.cgColor
        content.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(content)
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: container.topAnchor, constant: 18),
            content.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -18),
            content.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 18),
            content.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -18)
        ])
    }

    private func updateCategoryProfile(_ ratings: [String: Int]) {
        for (key, row) in categoryRows {
            let rating = ratings[key]
            let valid = rating.map { (0...5).contains($0) } == true
            row.0.text = valid ? "\(rating ?? 0) / 5" : "—"
            row.1.progress = valid ? Float(rating ?? 0) / 5 : 0
            row.1.superview?.accessibilityValue = valid ? "\(rating ?? 0) out of 5" : "Not rated"
        }
    }

    private func loadOwnRating() {
        guard let uid = Auth.auth().currentUser?.uid else {
            showOwnRating(nil)
            return
        }
        // Server first, saved copy when offline: a rating made on another device must not look unrated.
        ratingReference(uid).getDocument { [weak self] snapshot, _ in
            guard let self, Auth.auth().currentUser?.uid == uid else { return }
            self.showOwnRating(snapshot?.data())
        }
    }

    private func ratingReference(_ uid: String) -> DocumentReference {
        db.collection("ratings").document("\(uid)_\(Self.shopId(for: cafe.mapItem))")
    }

    /// Without a rating, only the Rate button shows.
    private func showOwnRating(_ data: [String: Any]?) {
        let score = (data?["score"] as? NSNumber)?.doubleValue
        let hasRating = score != nil
        personalCard.isHidden = !hasRating
        visitButton.isHidden = !hasRating
        rateButton.configuration?.title = hasRating ? "Rate again" : "Rate this café"
        savedPhoto.image = CachedCafePhoto.image(for: data?["photoURL"] as? String)
        savedPhoto.isHidden = savedPhoto.image == nil
        guard let score, let data else { return }
        updateCategoryProfile(data["ratings"] as? [String: Int] ?? [:])
        ratingLabel.text = "Your rating: \(String(format: "%.1f", score)) / 5"
        visitsLabel.text = "Number of visits: \(VisitCount.current(data))"
    }

    private func loadFriendsAverage() {
        guard let uid = Auth.auth().currentUser?.uid else {
            friendsLabel.isHidden = true
            return
        }
        let shopId = Self.shopId(for: cafe.mapItem)
        Task { [weak self] in
            // No friends' ratings, or no connection: show nothing.
            let scores = (try? await FeedService().friendScores(for: shopId, user: uid)) ?? []
            guard let self else { return }
            guard Auth.auth().currentUser?.uid == uid, !scores.isEmpty else {
                self.friendsLabel.isHidden = true
                return
            }
            let average = String(format: "%.1f", scores.reduce(0, +) / Double(scores.count))
            let people = scores.count == 1 ? "1 friend" : "\(scores.count) friends"
            self.friendsLabel.text = "★ Friends’ average: \(average) / 5 · \(people)"
            self.friendsLabel.accessibilityLabel = "Friends’ average: \(average) out of 5, from \(people)"
            self.friendsLabel.isHidden = false
        }
    }

    @objc private func logVisitTapped() {
        guard let uid = Auth.auth().currentUser?.uid else { return }
        visitButton.isEnabled = false
        let reference = ratingReference(uid)
        Task { [weak self] in
            guard let self else { return }
            do {
                // updatedAt stays the same, so logging a visit doesn't repost the rating to friends' feeds.
                let count = try await self.db.runTransaction { transaction, errorPointer in
                    do {
                        let data = try transaction.getDocument(reference).data() ?? [:]
                        let next = VisitCount.current(data) + 1
                        transaction.updateData([VisitCount.field: next], forDocument: reference)
                        return next
                    } catch {
                        errorPointer?.pointee = error as NSError
                        return nil
                    }
                }
                if let count = count as? Int, Auth.auth().currentUser?.uid == uid {
                    self.visitsLabel.text = "Number of visits: \(count)"
                    UIAccessibility.post(notification: .announcement, argument: self.visitsLabel.text)
                }
            } catch {
                self.showMessage("Couldn't log your visit", "Check your connection and try again.")
            }
            self.visitButton.isEnabled = true
        }
    }

    @objc private func placeDetailsTapped() {
        let details = MKMapItemDetailViewController(mapItem: cafe.mapItem)
        present(details, animated: true)
    }

    @objc private func rateTapped() {
        guard Auth.auth().currentUser != nil else {
            showMessage("Sign in to rate", "Log in to rate coffee shops.")
            return
        }
        let storyboard = self.storyboard ?? UIStoryboard(name: "Main", bundle: nil)
        guard let rate = storyboard.instantiateViewController(withIdentifier: "Rate") as? RateViewController else { return }
        rate.shopId = Self.shopId(for: cafe.mapItem)
        rate.shopName = shopName
        navigationController?.pushViewController(rate, animated: true)
    }

    @objc private func directionsTapped() {
        if !cafe.mapItem.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeWalking]) {
            showMessage("Couldn't open directions")
        }
    }

    @objc private func openMapsTapped() {
        if !cafe.mapItem.openInMaps() { showMessage("Couldn't open Apple Maps") }
    }

    @objc private func callTapped() {
        let digits = (cafe.mapItem.phoneNumber ?? "").filter { $0.isNumber || $0 == "+" }
        guard let url = URL(string: "tel:\(digits)") else { return }
        UIApplication.shared.open(url)
    }

    @objc private func websiteTapped() {
        guard let url = cafe.mapItem.url else { return }
        UIApplication.shared.open(url)
    }
}
