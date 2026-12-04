import UIKit

extension UIViewController {
    /// A short message that appears near the bottom of the screen and fades away.
    func showToast(_ message: String) {
        let toast = PaddedLabel()
        toast.horizontalPadding = 18
        toast.verticalPadding = 12
        toast.text = message
        toast.textAlignment = .center
        toast.numberOfLines = 0
        toast.font = .preferredFont(forTextStyle: .subheadline)
        toast.adjustsFontForContentSizeCategory = true
        toast.textColor = .blendCard
        toast.backgroundColor = .blendEspresso
        toast.cornerRadius = 14
        toast.clipsToBounds = true
        toast.alpha = 0
        toast.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(toast)
        NSLayoutConstraint.activate([
            toast.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            toast.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -16),
            toast.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor, constant: -40)
        ])
        UIAccessibility.post(notification: .announcement, argument: message)
        UIView.animate(withDuration: 0.25) { toast.alpha = 1 }
        UIView.animate(withDuration: 0.35, delay: 2.5, options: .beginFromCurrentState) { toast.alpha = 0 } completion: { _ in
            toast.removeFromSuperview()
        }
    }
}
