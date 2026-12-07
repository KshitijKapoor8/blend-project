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
    private var selectedPhoto: UIImage?
    private var loadedRatingUserID: String?
    private var isLoadingRating = false
    /// Shown only once an earlier rating of this shop has loaded.
    private let revisitRow = UIStackView()
    private let revisitSwitch = UISwitch()

    override func viewDidLoad() {
        super.viewDidLoad()
        titleLabel.text = "Rate \(shopName)"
        commentTextView.textContainerInset = UIEdgeInsets(top: 10, left: 8, bottom: 10, right: 8)
        for ratingView in ratingViews {
            ratingView.onChange = { [weak self] _ in self?.updateScore() }
        }
        updateScore()
        addRevisitRow()
        setRatingFieldsEnabled(false)
        loadExistingRating()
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
        var config = PHPickerConfiguration()
        config.filter = .images
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = self
        present(picker, animated: true)
    }

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        guard let provider = results.first?.itemProvider, provider.canLoadObject(ofClass: UIImage.self) else { return }
        provider.loadObject(ofClass: UIImage.self) { [weak self] image, _ in
            guard let image = image as? UIImage else { return }
            DispatchQueue.main.async {
                self?.selectedPhoto = image
                self?.photoImageView.image = image
                self?.photoImageView.isHidden = false
            }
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

        guard let photo = selectedPhoto, let imageData = photo.jpegData(compressionQuality: 0.5) else {
            saveRating(ratingRef, uid: uid, photoURL: nil, completion: finish)
            return
        }

        print("[RateVC] Preparing to upload rating photo…")
        let photoRef = storage.reference().child("rating_images/\(ratingRef.documentID).jpg")
        print("[RateVC] Upload path:", photoRef.fullPath)
        photoRef.putData(imageData, metadata: nil) { [weak self] _, error in
            guard let self = self else { return }
            if let error = error {
                print("[RateVC] Upload error:", error.localizedDescription)
                return finish(error)
            }
            print("[RateVC] Upload succeeded. Fetching downloadURL…")
            photoRef.downloadURL { url, error in
                if let error = error {
                    // Likely a read permission issue. Log and proceed without photo instead of blocking the rating.
                    print("[RateVC] downloadURL error:", error.localizedDescription)
                    print("[RateVC] Proceeding to save rating without photoURL due to downloadURL failure.")
                    self.saveRating(ratingRef, uid: uid, photoURL: nil, completion: finish)
                    return
                }
                guard let url = url else {
                    print("[RateVC] downloadURL returned nil URL; proceeding without photoURL.")
                    self.saveRating(ratingRef, uid: uid, photoURL: nil, completion: finish)
                    return
                }
                print("[RateVC] Got downloadURL:", url.absoluteString)
                self.saveRating(ratingRef, uid: uid, photoURL: url.absoluteString, completion: finish)
            }
        }
    }

    private func saveRating(_ ratingRef: DocumentReference, uid: String, photoURL: String?, completion: @escaping (Error?) -> Void) {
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
        // Only overwrite the photo when a new one was picked.
        if let photoURL = photoURL {
            data["photoURL"] = photoURL
        }

        let userRef = db.collection("users").document(uid)
        // Capture the form before the transaction: retries must use the same submitted choices.
        let submittedData = data
        let submittedCategories = categories
        let submittedShopID = shopId
        let isRevisit = revisitSwitch.isOn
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
                    // Freeze the old feed state before updatedAt changes, including pre-revisit records.
                    let oldUpdated = existing["updatedAt"] as? Timestamp
                    let oldCreated = existing["createdAt"] as? Timestamp
                    if RatingActivity.isRevisit(existing) == nil {
                        savedData[RatingActivity.activityField] = RatingActivity.preservedActivity(
                            existing, createdAt: oldCreated?.dateValue(), updatedAt: oldUpdated?.dateValue())
                    }
                    if existing[RatingActivity.postedAtField] as? Timestamp == nil {
                        savedData[RatingActivity.postedAtField] = oldUpdated ?? oldCreated ?? Timestamp(date: Date())
                    }
                }
                if existing != nil {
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
