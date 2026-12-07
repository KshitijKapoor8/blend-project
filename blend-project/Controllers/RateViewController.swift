import PhotosUI
import CoreLocation
import UIKit
import FirebaseAuth
import FirebaseFirestore
import FirebaseStorage

class RateViewController: UIViewController, PHPickerViewControllerDelegate {
    // Each rating view and its "n/5" label share a tag (0-4, one per category).
    @IBOutlet var ratingViews: [StarRatingView]!
    @IBOutlet var ratingLabels: [UILabel]!
    @IBOutlet weak var titleLabel: UILabel!
    @IBOutlet weak var scoreLabel: UILabel!
    /// Kept so the storyboard connection survives. It is hidden and replaced by `photoStrip`, which shows up to 3 photos.
    @IBOutlet weak var photoImageView: UIImageView!
    @IBOutlet weak var commentTextView: UITextView!

    // Set by whichever screen pushes this one (the cafe detail page).
    var shopId = ""
    var shopName = ""
    var shopCoordinate: CLLocationCoordinate2D?
    /// Opened from "I'm back": the revisit switch starts on.
    var startsAsRevisit = false

    // Firestore keys for each category, indexed by tag.
    private let categoryKeys = BlendScore.categoryKeys

    private let db = Firestore.firestore()
    private let storage = Storage.storage()
    private var loadedRatingUserID: String?
    private var isLoadingRating = false
    /// Shown only once an earlier rating of this shop has loaded.
    private let revisitRow = UIStackView()
    private let revisitSwitch = UISwitch()

    // MARK: Photos

    private static let maxPhotos = 3
    private static let thumbnailSize: CGFloat = 84

    /// A photo already saved on the rating (remote URL) or one just picked (not uploaded yet).
    private enum PhotoItem {
        case remote(String)
        case local(UIImage)
    }
    private var photoItems: [PhotoItem] = []
    /// The photo URLs stored on the rating when it was loaded, used to tell whether photos changed.
    private var originalPhotoURLs: [String] = []
    private let photoStrip = UIStackView()
    private var remoteImageCache: [String: UIImage] = [:]

    override func viewDidLoad() {
        super.viewDidLoad()
        titleLabel.text = "Rate \(shopName)"
        commentTextView.textContainerInset = UIEdgeInsets(top: 10, left: 8, bottom: 10, right: 8)
        for ratingView in ratingViews {
            ratingView.onChange = { [weak self] _ in self?.updateScore() }
        }
        updateScore()
        addRevisitRow()
        setupPhotoStrip()
        setRatingFieldsEnabled(false)
        loadExistingRating()
    }

    /// Replaces the single photo preview with a row of up to 3 thumbnails, each with a remove button.
    private func setupPhotoStrip() {
        photoStrip.axis = .horizontal
        photoStrip.spacing = 8
        photoStrip.alignment = .center
        photoStrip.isHidden = true
        photoImageView.isHidden = true

        if let parent = photoImageView.superview as? UIStackView,
           let index = parent.arrangedSubviews.firstIndex(of: photoImageView) {
            parent.insertArrangedSubview(photoStrip, at: index + 1)
        } else if let parent = photoImageView.superview {
            // Not inside a stack view: sit exactly where the old preview was.
            photoStrip.translatesAutoresizingMaskIntoConstraints = false
            parent.addSubview(photoStrip)
            NSLayoutConstraint.activate([
                photoStrip.topAnchor.constraint(equalTo: photoImageView.topAnchor),
                photoStrip.bottomAnchor.constraint(equalTo: photoImageView.bottomAnchor),
                photoStrip.leadingAnchor.constraint(equalTo: photoImageView.leadingAnchor),
                photoStrip.trailingAnchor.constraint(equalTo: photoImageView.trailingAnchor)
            ])
        }
    }

    private func renderPhotos() {
        photoStrip.arrangedSubviews.forEach {
            photoStrip.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
        for (index, item) in photoItems.enumerated() {
            photoStrip.addArrangedSubview(thumbnail(for: item, index: index))
        }
        // Keeps thumbnails left-aligned and at a fixed size.
        let spacer = UIView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        photoStrip.addArrangedSubview(spacer)
        photoStrip.isHidden = photoItems.isEmpty
    }

    private func thumbnail(for item: PhotoItem, index: Int) -> UIView {
        let size = Self.thumbnailSize
        let container = UIView()
        container.widthAnchor.constraint(equalToConstant: size).isActive = true
        container.heightAnchor.constraint(equalToConstant: size).isActive = true

        let imageView = UIImageView()
        imageView.translatesAutoresizingMaskIntoConstraints = false
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.layer.cornerRadius = 10
        imageView.backgroundColor = .blendLatte
        imageView.isAccessibilityElement = true
        imageView.accessibilityLabel = "Photo \(index + 1) of \(photoItems.count)"
        container.addSubview(imageView)
        NSLayoutConstraint.activate([
            imageView.topAnchor.constraint(equalTo: container.topAnchor),
            imageView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            imageView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: container.trailingAnchor)
        ])

        switch item {
        case .local(let image):
            imageView.image = image
        case .remote(let urlString):
            if let cached = remoteImageCache[urlString] {
                imageView.image = cached
            } else if let url = URL(string: urlString) {
                URLSession.shared.dataTask(with: url) { [weak self, weak imageView] data, _, _ in
                    guard let data, let image = UIImage(data: data) else { return }
                    DispatchQueue.main.async {
                        self?.remoteImageCache[urlString] = image
                        imageView?.image = image
                    }
                }.resume()
            }
        }

        let remove = UIButton(type: .system)
        remove.translatesAutoresizingMaskIntoConstraints = false
        remove.setImage(UIImage(systemName: "xmark"), for: .normal)
        remove.tintColor = .white
        remove.backgroundColor = UIColor.black.withAlphaComponent(0.55)
        remove.layer.cornerRadius = 14
        remove.accessibilityLabel = "Remove photo \(index + 1)"
        remove.addAction(UIAction { [weak self] _ in self?.removePhoto(at: index) }, for: .touchUpInside)
        container.addSubview(remove)
        NSLayoutConstraint.activate([
            remove.widthAnchor.constraint(equalToConstant: 28),
            remove.heightAnchor.constraint(equalToConstant: 28),
            remove.topAnchor.constraint(equalTo: container.topAnchor, constant: 4),
            remove.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -4)
        ])
        return container
    }

    private func removePhoto(at index: Int) {
        guard photoItems.indices.contains(index) else { return }
        photoItems.remove(at: index)
        renderPhotos()
    }

    /// "Mark as a revisit" switch, placed above the comment field.
    private func addRevisitRow() {
        let title = UILabel()
        title.text = "Mark as a revisit"
        title.font = .systemFont(ofSize: 16, weight: .semibold)
        title.textColor = .blendInk
        let detail = UILabel()
        detail.text = "Adds a visit and shares that you're back with friends in their Feed. Leave off to just edit your rating."
        detail.font = .preferredFont(forTextStyle: .footnote)
        detail.adjustsFontForContentSizeCategory = true
        detail.textColor = .blendMuted
        detail.numberOfLines = 0
        let text = UIStackView(arrangedSubviews: [title, detail])
        text.axis = .vertical
        text.spacing = 2
        revisitSwitch.onTintColor = .blendEspresso
        revisitSwitch.accessibilityLabel = "Mark as a revisit"
        revisitSwitch.accessibilityHint = "Adds a visit and posts it to friends' Feed"
        revisitRow.addArrangedSubview(text)
        revisitRow.addArrangedSubview(revisitSwitch)
        revisitRow.alignment = .center
        revisitRow.spacing = 12
        revisitRow.isHidden = true

        // The comment field sits in its own section of the screen's main stack.
        if let section = commentTextView.superview as? UIStackView,
           let main = section.superview as? UIStackView,
           let index = main.arrangedSubviews.firstIndex(of: section) {
            main.insertArrangedSubview(revisitRow, at: index)
        } else if let section = commentTextView.superview as? UIStackView {
            section.insertArrangedSubview(revisitRow, at: 0)
        }
    }

    private func loadExistingRating() {
        guard !shopId.isEmpty, !isLoadingRating, let uid = Auth.auth().currentUser?.uid else {
            return
        }
        loadedRatingUserID = nil
        isLoadingRating = true
        setRatingFieldsEnabled(false)

        let ratingRef = db.collection("ratings").document("\(uid)_\(shopId)")
        ratingRef.getDocument(source: .server) { [weak self] snapshot, error in
            guard let self else { return }
            self.isLoadingRating = false
            guard Auth.auth().currentUser?.uid == uid else { return }
            guard let snapshot, error == nil else {
                let alert = UIAlertController(
                    title: "Couldn't load your rating",
                    message: "Try again before making changes to this rating.",
                    preferredStyle: .alert
                )
                alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
                alert.addAction(UIAlertAction(title: "Retry", style: .default) { [weak self] _ in
                    self?.loadExistingRating()
                })
                self.present(alert, animated: true)
                return
            }

            let data = snapshot.data()
            let categories = data?["ratings"] as? [String: Int] ?? [:]
            for ratingView in self.ratingViews where self.categoryKeys.indices.contains(ratingView.tag) {
                let key = self.categoryKeys[ratingView.tag]
                ratingView.rating = categories[key] ?? 0
            }
            self.commentTextView.text = data?["comment"] as? String ?? ""

            // Photos: newer ratings store a "photoURLs" array, older ones a single "photoURL".
            let savedURLs = (data?["photoURLs"] as? [String])
                ?? (data?["photoURL"] as? String).map { [$0] }
                ?? []
            self.originalPhotoURLs = savedURLs
            // Keep anything picked before a retry finished; saved photos come first.
            let pickedPhotos = self.photoItems.filter {
                if case .local = $0 { return true }
                return false
            }
            self.photoItems = Array((savedURLs.map { PhotoItem.remote($0) } + pickedPhotos).prefix(Self.maxPhotos))
            self.renderPhotos()

            // Revisiting only makes sense once you've rated the shop before.
            self.revisitRow.isHidden = data == nil
            self.revisitSwitch.isOn = data != nil && self.startsAsRevisit
            if data == nil {
                self.titleLabel.text = "Rate \(self.shopName)"
            } else {
                self.titleLabel.text = self.startsAsRevisit ? "Back at \(self.shopName)" : "Rate \(self.shopName) again"
            }
            self.updateScore()
            self.loadedRatingUserID = uid
            self.setRatingFieldsEnabled(true)
        }
    }

    private func setRatingFieldsEnabled(_ enabled: Bool) {
        for ratingView in ratingViews {
            ratingView.isUserInteractionEnabled = enabled
        }
        commentTextView.isEditable = enabled
        revisitSwitch.isEnabled = enabled
    }

    private var blendScore: Double {
        var ratings: [String: Double] = [:]
        for ratingView in ratingViews where categoryKeys.indices.contains(ratingView.tag) {
            ratings[categoryKeys[ratingView.tag]] = Double(ratingView.rating)
        }
        return BlendScore.starAverage(ratings: ratings) ?? 0
    }

    private func updateScore() {
        for ratingView in ratingViews {
            ratingLabels.first { $0.tag == ratingView.tag }?.text = "\(ratingView.rating)/5"
        }
        scoreLabel.text = String(format: "%.1f", blendScore)
    }

    @IBAction func addPhotoTapped(_ sender: Any) {
        let remaining = Self.maxPhotos - photoItems.count
        guard remaining > 0 else {
            showMessage("Photo limit reached", "You can add up to \(Self.maxPhotos) photos. Remove one to add another.")
            return
        }
        var config = PHPickerConfiguration()
        config.filter = .images
        config.selectionLimit = remaining
        config.selection = .ordered
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = self
        present(picker, animated: true)
    }

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        let providers = results.map(\.itemProvider).filter { $0.canLoadObject(ofClass: UIImage.self) }
        guard !providers.isEmpty else { return }

        var loaded = [UIImage?](repeating: nil, count: providers.count)
        let group = DispatchGroup()
        for (index, provider) in providers.enumerated() {
            group.enter()
            provider.loadObject(ofClass: UIImage.self) { image, _ in
                // Write results on the main queue so the array is never mutated from two threads.
                DispatchQueue.main.async {
                    loaded[index] = image as? UIImage
                    group.leave()
                }
            }
        }
        group.notify(queue: .main) { [weak self] in
            guard let self else { return }
            let room = max(0, Self.maxPhotos - self.photoItems.count)
            let newImages = loaded.compactMap { $0 }.prefix(room)
            self.photoItems.append(contentsOf: newImages.map { PhotoItem.local($0) })
            self.renderPhotos()
        }
    }

    @IBAction func postRatingTapped(_ sender: UIButton) {
        view.endEditing(true)
        guard let uid = Auth.auth().currentUser?.uid else {
            showMessage("Not signed in", "Please log in and try again.")
            return
        }
        guard !shopId.isEmpty else {
            showMessage("No shop selected", "Open a coffee shop to rate it.")
            return
        }
        guard loadedRatingUserID == uid else {
            loadExistingRating()
            return
        }

        guard ratingViews.contains(where: { $0.rating > 0 }) else {
            showMessage("Add a rating", "Give at least one category a star before posting.")
            return
        }

        let storageBucket = Storage.storage().reference().bucket
        print("[RateVC] UID:", uid)
        print("[RateVC] Storage bucket:", storageBucket)

        sender.isEnabled = false
        // One rating per user per shop; posting again updates it.
        let ratingRef = db.collection("ratings").document("\(uid)_\(shopId)")

        let finish: (Error?) -> Void = { [weak self] error in
            sender.isEnabled = true
            if let error = error {
                self?.showMessage("Couldn't post rating", error.localizedDescription)
            } else {
                self?.navigationController?.popViewController(animated: true)
            }
        }

        let items = photoItems
        let hasNewPhotos = items.contains {
            if case .local = $0 { return true }
            return false
        }
        let keptURLs: [String] = items.compactMap {
            if case .remote(let url) = $0 { return url }
            return nil
        }

        // Nothing changed about the photos: leave them untouched on the rating.
        if !hasNewPhotos && keptURLs == originalPhotoURLs {
            saveRating(ratingRef, uid: uid, photoURLs: nil, completion: finish)
            return
        }
        // Only removals (or reordering of saved photos): no uploads needed.
        if !hasNewPhotos {
            saveRating(ratingRef, uid: uid, photoURLs: keptURLs, completion: finish)
            return
        }

        print("[RateVC] Preparing to upload \(items.count) rating photo(s)…")
        var finalURLs = [String?](repeating: nil, count: items.count)
        var uploadError: Error?
        let group = DispatchGroup()

        for (index, item) in items.enumerated() {
            switch item {
            case .remote(let url):
                finalURLs[index] = url
            case .local(let image):
                guard let imageData = image.jpegData(compressionQuality: 0.5) else { continue }
                group.enter()
                // A unique name per upload so new photos never overwrite saved ones.
                let photoRef = storage.reference().child("rating_images/\(ratingRef.documentID)_\(UUID().uuidString).jpg")
                print("[RateVC] Upload path:", photoRef.fullPath)
                photoRef.putData(imageData, metadata: nil) { _, error in
                    if let error = error {
                        print("[RateVC] Upload error:", error.localizedDescription)
                        DispatchQueue.main.async {
                            uploadError = uploadError ?? error
                            group.leave()
                        }
                        return
                    }
                    photoRef.downloadURL { url, error in
                        DispatchQueue.main.async {
                            if let url = url {
                                print("[RateVC] Got downloadURL:", url.absoluteString)
                                finalURLs[index] = url.absoluteString
                            } else {
                                // Likely a read permission issue. Skip this photo instead of blocking the rating.
                                print("[RateVC] downloadURL failed, skipping this photo:", error?.localizedDescription ?? "nil URL")
                            }
                            group.leave()
                        }
                    }
                }
            }
        }

        group.notify(queue: .main) { [weak self] in
            if let uploadError {
                return finish(uploadError)
            }
            self?.saveRating(ratingRef, uid: uid, photoURLs: finalURLs.compactMap { $0 }, completion: finish)
        }
    }

    /// - Parameter photoURLs: The full list of photos for this rating, or nil to leave the saved photos as they are.
    private func saveRating(_ ratingRef: DocumentReference, uid: String, photoURLs: [String]?, completion: @escaping (Error?) -> Void) {
        var categories: [String: Int] = [:]
        for ratingView in ratingViews where categoryKeys.indices.contains(ratingView.tag) {
            categories[categoryKeys[ratingView.tag]] = ratingView.rating
        }

        var data: [String: Any] = [
            "userId": uid,
            "shopId": shopId,
            "shopName": shopName,
            "ratings": categories,
            "inSummary": true,
            "score": (blendScore * 10).rounded() / 10,
            "scoreMethod": "weightedAverage-blank-categories-v2",
            "scoreWeights": BlendScore.defaultWeights,
            "comment": commentTextView.text.trimmingCharacters(in: .whitespacesAndNewlines),
            "updatedAt": FieldValue.serverTimestamp()
        ]
        if let coordinate = shopCoordinate, CLLocationCoordinate2DIsValid(coordinate),
           coordinate.latitude.isFinite, coordinate.longitude.isFinite {
            data["shopLocation"] = ["latitude": coordinate.latitude, "longitude": coordinate.longitude]
        }
        // Only touch photos when they changed. "photoURL" keeps the first photo so existing Feed code still works.
        if let photoURLs = photoURLs {
            data["photoURLs"] = photoURLs
            if let first = photoURLs.first {
                data["photoURL"] = first
            }
        }

        let userRef = db.collection("users").document(uid)
        // Capture the form before the transaction: retries must use the same submitted choices.
        let submittedData = data
        let submittedCategories = categories
        let submittedShopID = shopId
        let isRevisit = revisitSwitch.isOn
        let removedAllPhotos = photoURLs?.isEmpty == true
        db.runTransaction({ transaction, errorPointer -> Any? in
            do {
                let snapshot = try transaction.getDocument(ratingRef)
                let existing = snapshot.exists ? snapshot.data() ?? [:] : nil
                let before = ShopService.countedRatings(in: existing)
                try ShopService.add(ShopSummary.change(from: before, to: submittedCategories), for: submittedShopID, to: transaction)
                var savedData = submittedData
                if let counts = RatingActivity.counts(existing: existing, isRevisit: isRevisit) {
                    savedData[VisitCount.field] = counts.visits
                    savedData[RatingActivity.ratingCountField] = counts.ratings
                    savedData[RatingActivity.activityField] = counts.activity
                    savedData[RatingActivity.postedAtField] = FieldValue.serverTimestamp()
                } else if let existing {
                    // An edit is a rating: the Feed shows it as a full card, in the same place as before.
                    let oldUpdated = existing["updatedAt"] as? Timestamp
                    let oldCreated = existing["createdAt"] as? Timestamp
                    savedData[RatingActivity.activityField] = RatingActivity.edit
                    if existing[RatingActivity.postedAtField] as? Timestamp == nil {
                        savedData[RatingActivity.postedAtField] = oldUpdated ?? oldCreated ?? Timestamp(date: Date())
                    }
                }
                if existing != nil {
                    // The user removed every photo: clear the legacy single-photo field too.
                    if removedAllPhotos {
                        savedData["photoURL"] = FieldValue.delete()
                    }
                    transaction.setData(savedData, forDocument: ratingRef, merge: true)
                } else {
                    savedData["createdAt"] = FieldValue.serverTimestamp()
                    transaction.setData(savedData, forDocument: ratingRef)
                    transaction.setData(["shopsVisitedCount": FieldValue.increment(Int64(1))], forDocument: userRef, merge: true)
                }
                return nil
            } catch {
                errorPointer?.pointee = error as NSError
                return nil
            }
        }, completion: { _, error in completion(error) })
    }
}
