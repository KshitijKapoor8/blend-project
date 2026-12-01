import FirebaseAuth
import FirebaseFirestore
import MapKit
import UIKit

/// A coffee shop's page, opened from Discover (map pin or list row), with a Rate button.
final class CafeDetailViewController: UIViewController {
    private let cafe: NearbyCafe
    private let db = Firestore.firestore()
    private let ratingLabel = UILabel()
    private let communityLabel = UILabel()
    private let communityPhotos = SharedCafePhotosView()
    private var communityListeners: [ListenerRegistration] = []
    private let rateButton = UIButton(type: .system)
    private var hasRating = false
    private var categoryRows: [String: (UILabel, UIProgressView)] = [:]

    init(cafe: NearbyCafe) {
        self.cafe = cafe
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("Use init(cafe:)") }

    /// Stable id used in the "<uid>_<shopId>" rating document id.
    static func shopId(for item: MKMapItem) -> String {
        let raw: String
        if let identifier = item.identifier?.rawValue, !identifier.isEmpty {
            raw = identifier
        } else {
            let coordinate = item.location.coordinate
            raw = String(format: "%@-%.5f-%.5f", item.name ?? "shop", coordinate.latitude, coordinate.longitude)
        }
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-"))
        return String(raw.unicodeScalars.map { allowed.contains($0) ? Character($0) : "-" })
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

        ratingLabel.font = .preferredFont(forTextStyle: .body)
        ratingLabel.adjustsFontForContentSizeCategory = true
        ratingLabel.textColor = .blendInk
        ratingLabel.numberOfLines = 0
        ratingLabel.text = "Your rating: Loading…"
        ratingLabel.isHidden = false

        let personal = UIStackView(arrangedSubviews: [sectionHeading("Your café profile"), ratingLabel])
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
        rateConfig.title = "Rate this shop"
        rateConfig.image = UIImage(systemName: "cup.and.saucer.fill")
        rateConfig.imagePadding = 8
        rateConfig.baseBackgroundColor = .blendEspresso
        rateConfig.baseForegroundColor = .white
        rateConfig.cornerStyle = .large
        rateButton.configuration = rateConfig
        rateButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 50).isActive = true
        rateButton.addTarget(self, action: #selector(rateTapped), for: .touchUpInside)

        communityLabel.font = .preferredFont(forTextStyle: .body)
        communityLabel.adjustsFontForContentSizeCategory = true
        communityLabel.textColor = .blendInk
        communityLabel.numberOfLines = 0
        let photosHeading = UILabel()
        photosHeading.text = "Through the community’s lens"
        photosHeading.font = .preferredFont(forTextStyle: .headline)
        photosHeading.adjustsFontForContentSizeCategory = true
        photosHeading.numberOfLines = 0
        photosHeading.accessibilityTraits = .header
        let moreDetails = secondaryButton("More place details", symbol: "info.circle",
                                          action: #selector(placeDetailsTapped))
        let directions = secondaryButton("Walking directions", symbol: "figure.walk", action: #selector(directionsTapped))
        let openMaps = secondaryButton("Open in Apple Maps", symbol: "map", action: #selector(openMapsTapped))
        var actions: [UIView] = [rateButton, moreDetails, directions, openMaps]
        if item.phoneNumber?.isEmpty == false {
            actions.append(secondaryButton("Call", symbol: "phone", action: #selector(callTapped)))
        }
        if item.url != nil {
            actions.append(secondaryButton("Website", symbol: "safari", action: #selector(websiteTapped)))
        }

        personal.addArrangedSubview(rateButton)
        let personalCard = card(personal, background: .blendCard)
        let community = UIStackView(arrangedSubviews: [sectionHeading("Around the Blend community"), communityLabel])
        community.axis = .vertical
        community.spacing = 8
        let communityCard = card(community, background: .blendLatte.withAlphaComponent(0.45))
        let photosCaption = UILabel()
        photosCaption.text = "Café moments shared by Blend members"
        photosCaption.font = .preferredFont(forTextStyle: .subheadline)
        photosCaption.adjustsFontForContentSizeCategory = true
        photosCaption.textColor = .blendMuted
        photosCaption.numberOfLines = 0
        let photoSection = UIStackView(arrangedSubviews: [photosHeading, photosCaption, communityPhotos])
        photoSection.axis = .vertical
        photoSection.spacing = 10
        // Keep logistics below the café's personal and community story.
        actions.removeFirst()
        let visit = UIStackView(arrangedSubviews: [sectionHeading("Plan your visit"), preview] + actions)
        visit.axis = .vertical
        visit.spacing = 10
        let stack = UIStackView(arrangedSubviews: [back, identity, title, details, personalCard,
                                                  communityCard, photoSection, card(visit, background: .blendCard)])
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
        loadOwnRating() // Refreshes after returning from the Rate screen.
        observeCommunity()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        communityListeners.forEach { $0.remove() }
        communityListeners.removeAll()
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
        return container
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
        hasRating = false
        updateCategoryProfile([:])
        rateButton.configuration?.title = "Rate this shop"
        guard let uid = Auth.auth().currentUser?.uid else {
            ratingLabel.text = "Your rating: Sign in to rate this café"
            return
        }
        ratingLabel.text = "Your rating: Loading…"
        let id = "\(uid)_\(Self.shopId(for: cafe.mapItem))"
        db.collection("ratings").document(id).getDocument { [weak self] snapshot, error in
            guard let self, Auth.auth().currentUser?.uid == uid else { return }
            if error != nil {
                self.ratingLabel.text = "Your rating: Couldn't load. Reopen this page to retry."
                return
            }
            self.updateCategoryProfile(snapshot?.data()?["ratings"] as? [String: Int] ?? [:])
            if let score = (snapshot?.data()?["score"] as? NSNumber)?.doubleValue {
                self.hasRating = true
                self.ratingLabel.text = "Your rating: \(String(format: "%.1f", score)) / 5"
            } else {
                self.ratingLabel.text = "Your rating: Not rated yet"
            }
            self.rateButton.configuration?.title = self.hasRating ? "Update your rating" : "Rate this shop"
        }
    }

    private func observeCommunity() {
        communityListeners.forEach { $0.remove() }
        communityListeners.removeAll()
        guard Auth.auth().currentUser != nil else {
            communityLabel.text = "Blend community: Sign in to view ratings"
            communityPhotos.showMessage("Sign in to view community photos.")
            return
        }
        communityLabel.text = "Blend community: Loading…"
        communityPhotos.showMessage("Loading community photos…")
        let summary = db.collection("cafeCommunity").document(Self.shopId(for: cafe.mapItem))
        communityListeners.append(summary.addSnapshotListener { [weak self] snapshot, error in
            guard let self else { return }
            guard error == nil else {
                self.communityLabel.text = "Blend community: Ratings currently unavailable"
                return
            }
            let data = snapshot?.data()
            let count = (data?["ratingCount"] as? NSNumber)?.intValue ?? 0
            if count > 0, let average = (data?["average"] as? NSNumber)?.doubleValue,
               average.isFinite, (0...5).contains(average) {
                self.communityLabel.text = "Blend community: \(String(format: "%.1f", average)) / 5 · \(count) \(count == 1 ? "rating" : "ratings")"
            } else {
                self.communityLabel.text = "Blend community: No ratings yet"
            }
        })
        communityListeners.append(summary.collection("photos").order(by: "updatedAt", descending: true)
            .limit(to: 12).addSnapshotListener { [weak self] snapshot, error in
                guard let self else { return }
                guard let snapshot, error == nil else {
                    self.communityPhotos.showMessage("Community photos currently unavailable.")
                    return
                }
                let urls = snapshot.documents.compactMap { document -> URL? in
                    guard let value = document.data()["url"] as? String,
                          let url = URL(string: value), url.scheme == "https",
                          url.host == "firebasestorage.googleapis.com" else { return nil }
                    return url
                }
                self.communityPhotos.showPhotos(urls)
            })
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
