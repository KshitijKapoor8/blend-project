//
//  SettingsViewController.swift
//  blend-project
//

import UIKit
import FirebaseAuth
import FirebaseFirestore
import FirebaseStorage
import PhotosUI

class SettingsViewController: UIViewController, UITextViewDelegate {
    @IBOutlet weak var settingsStack: UIStackView!
    @IBOutlet weak var bioTextView: UITextView!
    @IBOutlet weak var bioCountLabel: UILabel!
    @IBOutlet weak var locationField: UITextField!
    @IBOutlet weak var radiusSlider: UISlider!
    @IBOutlet weak var radiusLabel: UILabel!

    @IBOutlet weak var profileImageView: UIImageView!

    private let bioLimit = 150
    private let db = Firestore.firestore()
    private let storage = Storage.storage() // Added

    // On loading set constrants and check user authentication details
    override func viewDidLoad() {
        super.viewDidLoad()
        bioTextView.delegate = self
        bioTextView.textContainerInset = UIEdgeInsets(top: 10, left: 8, bottom: 10, right: 8)

        updateBioCount()
        radiusChanged(radiusSlider)
        loadSettings()
        var config = UIButton.Configuration.tinted()
        config.title = "Coffee preferences"
        config.image = UIImage(systemName: "slider.horizontal.3")
        config.imagePadding = 8
        config.baseBackgroundColor = .blendLatte
        config.baseForegroundColor = .blendEspresso
        let button = UIButton(configuration: config, primaryAction: UIAction { [weak self] _ in
            self?.navigationController?.pushViewController(CoffeePreferencesViewController(), animated: true)
        })
        button.accessibilityIdentifier = "coffeePreferencesSettings"
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true
        settingsStack.insertArrangedSubview(button, at: 1)
    }

    // Get the attributes from backend and show in settings
    private func loadSettings() {
        guard let uid = Auth.auth().currentUser?.uid else {
            print("No signed-in user")
            return
        }
        db.collection("users").document(uid).getDocument { [weak self] snap, error in
            guard let self = self, let data = snap?.data() else { return }
            self.bioTextView.text = data["bio"] as? String ?? ""
            self.locationField.text = data["locationName"] as? String ?? ""
            self.radiusSlider.value = (data["radiusMiles"] as? NSNumber)?.floatValue ?? 5

            // Load existing profile image
            if let photoURLString = data["photoURL"] as? String,
               !photoURLString.isEmpty,
               let url = URL(string: photoURLString) {
                URLSession.shared.dataTask(with: url) { data, _, _ in
                    if let data = data, let image = UIImage(data: data) {
                        DispatchQueue.main.async {
                            self.profileImageView.image = image
                        }
                    }
                }.resume()
            }

            self.updateBioCount()
            self.radiusChanged(self.radiusSlider)
        }
    }

    func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
        let current = textView.text as NSString
        return current.replacingCharacters(in: range, with: text).count <= bioLimit
    }

    func textViewDidChange(_ textView: UITextView) {
        updateBioCount()
    }

    private func updateBioCount() {
        bioCountLabel.text = "\(bioTextView.text.count)/\(bioLimit)"
    }

    @IBAction func radiusChanged(_ sender: UISlider) {
        sender.value = sender.value.rounded()
        radiusLabel.text = "\(Int(sender.value)) mi"
    }

    @IBAction func useCurrentLocationTapped(_ sender: UIButton) {
        locationField.text = "Austin, TX"
    }

    @IBAction func changePhotoTapped(_ sender: UIButton) {
        // Open the native photo picker
        var config = PHPickerConfiguration()
        config.selectionLimit = 1
        config.filter = .images
        
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = self
        present(picker, animated: true)
    }

    @IBAction func saveTapped(_ sender: UIButton) {
        view.endEditing(true)
        guard let user = Auth.auth().currentUser else {
            showMessage("Not signed in", "Please log in and try again.")
            return
        }
        let ref = db.collection("users").document(user.uid)

        ref.getDocument { [weak self] snap, error in
            guard let self = self else { return }
            if let error = error {
                self.showMessage("Save failed", error.localizedDescription)
                return
            }
            let existing = snap?.data() ?? [:]

            var data: [String: Any] = [
                "bio": self.bioTextView.text ?? "",
                "locationName": self.locationField.text ?? "",
                "radiusMiles": Int(self.radiusSlider.value)
            ]

            let emailPrefix = (user.email ?? "").components(separatedBy: "@").first ?? ""
            let defaults: [String: Any] = [
                "email": user.email ?? "",
                "username": emailPrefix,
                "usernameLower": emailPrefix.lowercased(),
                "photoURL": existing["photoURL"] ?? "", // Preserve existing photoURL
                "shopsVisitedCount": 0,
                "createdAt": FieldValue.serverTimestamp()
            ]
            for (key, value) in defaults where existing[key] == nil {
                data[key] = value
            }

            ref.setData(data, merge: true) { error in
                if let error = error {
                    self.showMessage("Save failed", error.localizedDescription)
                } else {
                    FriendsService().publishSharedProfile(for: user.uid)
                    self.navigationController?.popViewController(animated: true)
                }
            }
        }
    }
    
    // Helper to show alerts
    private func showMessage(_ title: String, _ message: String) {
        let alert = UIAlertController(title: title, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
}

// Photo upload and Firebase details
extension SettingsViewController: PHPickerViewControllerDelegate {
    
    // Photo picker
    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        
        guard let provider = results.first?.itemProvider, provider.canLoadObject(ofClass: UIImage.self) else { return }
        
        provider.loadObject(ofClass: UIImage.self) { [weak self] image, error in
            guard let selectedImage = image as? UIImage else { return }
            
            DispatchQueue.main.async {
                self?.profileImageView.image = selectedImage
            }
            
            self?.uploadImageToFirebase(image: selectedImage)
        }
    }
    
    // Upload image back to Firebase storage
    private func uploadImageToFirebase(image: UIImage) {
        guard let imageData = image.jpegData(compressionQuality: 0.5),
              let uid = Auth.auth().currentUser?.uid else { return }
        
        let storageRef = storage.reference().child("profile_images/\(uid).jpg")
        
        storageRef.putData(imageData, metadata: nil) { [weak self] metadata, error in
            if let error = error {
                print("Failed to upload image: \(error.localizedDescription)")
                return
            }
            
            storageRef.downloadURL { url, error in
                guard let downloadURL = url else { return }
                self?.updateFirestorePhotoURL(url: downloadURL.absoluteString, uid: uid)
            }
        }
    }
    
    // Update Firestore with the storage URL
    private func updateFirestorePhotoURL(url: String, uid: String) {
        db.collection("users").document(uid).updateData([
            "photoURL": url
        ]) { error in
            if let error = error {
                print("Error updating Firestore: \(error.localizedDescription)")
            } else {
                print("Successfully updated photoURL!")
                FriendsService().publishSharedProfile(for: uid)
            }
        }
    }
}
