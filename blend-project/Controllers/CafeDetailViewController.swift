import FirebaseAuth
import FirebaseFirestore
import MapKit
import UIKit

/// A coffee shop's page, opened from Discover (map pin or list row), with a Rate button.
final class CafeDetailViewController: UIViewController {
    private let cafe: NearbyCafe
    private let db = Firestore.firestore()
    private let photoStrip = CafePhotoStrip()
    private var ownPhoto: CafePhoto?
    private var friends = ShopService.FriendsRatings()
    private var totals: ShopSummary?
    private var totalsLoaded = false
    private var ownUncounted = ShopSummary()
    private let rateButton = UIButton(type: .system)
    /// Shown once you've rated the café: rate it again as a revisit, which posts "is back at" to friends' Feed.
    private let imBackButton = UIButton(type: .system)
    /// The filled "Rate this café" look, restored if your rating is deleted.
    private var rateButtonStyle = UIButton.Configuration.filled()
    private let personalCard = RatingSummaryCard(title: "Your rating", collapsible: true)
    private lazy var friendsButton = secondaryButton("View your friends’ ratings", symbol: "person.2", action: #selector(friendsTapped))
    private let everyoneCard = RatingSummaryCard(title: "Overall Blend rating")
    private var totalsNeedReload = true
    private lazy var visitButton = secondaryButton("Log visit", symbol: "plus.circle", action: #selector(logVisitTapped))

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
        identity.text = "Cafe page"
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
        details.text = [cafe.distanceText.map { $0 + " away" }, item.address?.fullAddress].compactMap { $0 }.joined(separator: "\n")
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

        var rateConfig = UIButton.Configuration.filled()
        rateConfig.title = "Rate this café"
        rateConfig.image = UIImage(systemName: "cup.and.saucer.fill")
        rateConfig.imagePadding = 8
        rateConfig.baseBackgroundColor = .blendEspresso
        rateConfig.baseForegroundColor = .white
        rateConfig.cornerStyle = .large
        rateButton.configuration = rateConfig
        rateButtonStyle = rateConfig
        rateButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 50).isActive = true
        rateButton.addTarget(self, action: #selector(rateTapped), for: .touchUpInside)

        var backConfig = rateConfig
        backConfig.title = "I'm back"
        backConfig.image = UIImage(systemName: "arrow.triangle.2.circlepath")
        imBackButton.configuration = backConfig
        imBackButton.accessibilityHint = "Rates this café again as a revisit and shares it with friends"
        imBackButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 50).isActive = true
        imBackButton.addTarget(self, action: #selector(imBackTapped), for: .touchUpInside)
        imBackButton.isHidden = true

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

        let rateRow = UIStackView(arrangedSubviews: [rateButton, visitButton])
        rateRow.spacing = 10
        rateRow.distribution = .fillEqually
        visitButton.isHidden = true
        // Keep logistics below the café's personal notes.
        let visit = UIStackView(arrangedSubviews: [sectionHeading("Plan your visit"), preview] + actions)
        visit.axis = .vertical
        visit.spacing = 10
        let rateSection = UIStackView(arrangedSubviews: [imBackButton, rateRow])
        rateSection.axis = .vertical
        rateSection.spacing = 10
        let stack = UIStackView(arrangedSubviews: [back, photoStrip, identity, title, details, personalCard, rateSection,
                                                  everyoneCard, friendsButton, card(visit, background: .blendCard)])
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
        friendsButton.isHidden = true
        loadFriends()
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
        // Totals and friends load once, and totals again after rating.
        if totalsNeedReload {
            totalsNeedReload = false
            loadEveryone()
        }
        loadOwnRating() // Refreshes after returning from the Rate screen.
    }

    private static func secondaryStyle(_ title: String, symbol: String) -> UIButton.Configuration {
        var config = UIButton.Configuration.tinted()
        config.title = title
        config.image = UIImage(systemName: symbol)
        config.imagePadding = 8
        config.baseBackgroundColor = .blendLatte
        config.baseForegroundColor = .blendEspresso
        config.cornerStyle = .large
        return config
    }

    private func secondaryButton(_ title: String, symbol: String, action: Selector) -> UIButton {
        let button = UIButton(configuration: Self.secondaryStyle(title, symbol: symbol))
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

    private func loadOwnRating() {
        guard let uid = Auth.auth().currentUser?.uid else {
            showOwnRating(nil)
            return
        }
        // Server first, saved copy when offline: a rating made on another device must not look unrated.
        ratingReference(uid).getDocument { [weak self] snapshot, _ in
            guard let self, Auth.auth().currentUser?.uid == uid else { return }
            self.showOwnRating(snapshot?.data())
            guard let snapshot, !snapshot.metadata.isFromCache, let data = snapshot.data() else { return }
            Task { @MainActor [weak self] in
                if await ShopService().addOlderRating(id: snapshot.documentID, data: data, user: uid) {
                    self?.loadEveryone(ownJustCounted: true)
                }
            }
        }
    }

    private func ratingReference(_ uid: String) -> DocumentReference {
        db.collection("ratings").document("\(uid)_\(Self.shopId(for: cafe.mapItem))")
    }

    /// Without a rating, only the Rate button shows.
    private func showOwnRating(_ data: [String: Any]?) {
        let score = data.flatMap { BlendScore.savedRatingScore($0) }
        let hasRating = score != nil
        personalCard.isHidden = !hasRating
        visitButton.isHidden = !hasRating
        imBackButton.isHidden = !hasRating
        // Once rated, I'm back is the main action and this button just edits your rating.
        rateButton.configuration = hasRating ? Self.secondaryStyle("Edit rating", symbol: "pencil") : rateButtonStyle
        rateButton.accessibilityHint = hasRating ? "Changes your rating without posting a revisit" : nil
        let date = (data?["updatedAt"] as? Timestamp)?.dateValue() ?? .distantPast
        ownPhoto = CafePhoto(urlString: data?["photoURL"] as? String, date: date, isOwn: true)
        showPhotos()
        ownUncounted = ShopSummary()
        if let data, ShopService.countedRatings(in: data) == nil,
           let raw = data["ratings"] as? [String: Int], let stars = ShopSummary.normalized(raw) {
            ownUncounted = ownUncounted.applying(ShopSummary.change(from: nil, to: stars))
        }
        showEveryone()
        guard let score, let data else { return }
        personalCard.showStars(data["ratings"] as? [String: Int] ?? [:])
        personalCard.overall.text = "★ \(String(format: "%.1f", score)) / 5"
        personalCard.detail.text = VisitCount.text(VisitCount.current(data))
    }

    /// One read: the shop's running totals cover everyone's ratings.
    private func loadEveryone(ownJustCounted: Bool = false) {
        let shopId = Self.shopId(for: cafe.mapItem)
        Task { [weak self] in
            let summary = try? await ShopService().summary(for: shopId)
            guard let self else { return }
            if let summary {
                self.totals = summary
                if ownJustCounted { self.ownUncounted = ShopSummary() }
            }
            self.totalsLoaded = true
            self.showEveryone()
        }
    }

    /// Totals, plus ratings on this page from before totals existed.
    private func showEveryone() {
        guard totalsLoaded else { return }
        guard let totals else {
            everyoneCard.showNotice("Couldn't load ratings. Open this café again to retry.")
            return
        }
        let all = totals.adding(ownUncounted).adding(friends.uncounted)
        if all.weightedScore == nil {
            everyoneCard.showNotice("Be the first to rate this coffee shop!")
        } else {
            everyoneCard.show(all, person: "Blend user", people: "Blend users")
        }
    }

    private func loadFriends() {
        guard let uid = Auth.auth().currentUser?.uid else { return }
        let shopId = Self.shopId(for: cafe.mapItem)
        Task { [weak self] in
            guard let ratings = try? await ShopService().friendsRatings(for: shopId, user: uid),
                  Auth.auth().currentUser?.uid == uid, let self else { return }
            self.friends = ratings
            self.friendsButton.isHidden = ratings.entries.isEmpty
            self.friendsButton.configuration?.title = "View your friends’ ratings (\(ratings.entries.count))"
            self.showEveryone()
            self.showPhotos()
        }
    }

    @objc private func friendsTapped() {
        navigationController?.pushViewController(
            FriendRatingsViewController(shopName: shopName, ratings: friends), animated: true)
    }

    private func showPhotos() {
        photoStrip.show(CafePhoto.gallery(own: ownPhoto, friends: friends.photos))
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
                    self.personalCard.detail.text = VisitCount.text(count)
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    self.showToast("✓ Visit logged! \(VisitCount.text(count)).")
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

    @objc private func rateTapped() { openRate(asRevisit: false) }

    @objc private func imBackTapped() { openRate(asRevisit: true) }

    private func openRate(asRevisit: Bool) {
        guard Auth.auth().currentUser != nil else {
            showMessage("Sign in to rate", "Log in to rate coffee shops.")
            return
        }
        let storyboard = self.storyboard ?? UIStoryboard(name: "Main", bundle: nil)
        guard let rate = storyboard.instantiateViewController(withIdentifier: "Rate") as? RateViewController else { return }
        rate.shopId = Self.shopId(for: cafe.mapItem)
        rate.shopName = shopName
        rate.shopCoordinate = cafe.mapItem.location.coordinate
        rate.startsAsRevisit = asRevisit
        totalsNeedReload = true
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
