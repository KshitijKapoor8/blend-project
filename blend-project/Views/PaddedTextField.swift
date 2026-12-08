import UIKit

/// Text field with inner padding and an optional SF Symbol on the left.
class PaddedTextField: UITextField {
    @IBInspectable var leftSymbol: String? {
        didSet { configureLeftSymbol() }
    }

    private let padding: CGFloat = 12
    private let iconSize: CGFloat = 16

    private var textInsets: UIEdgeInsets {
        let left = leftSymbol == nil ? padding : padding + iconSize + 8
        return UIEdgeInsets(top: 0, left: left, bottom: 0, right: padding)
    }

    override func textRect(forBounds bounds: CGRect) -> CGRect {
        bounds.inset(by: textInsets)
    }

    override func editingRect(forBounds bounds: CGRect) -> CGRect {
        bounds.inset(by: textInsets)
    }

    override func placeholderRect(forBounds bounds: CGRect) -> CGRect {
        bounds.inset(by: textInsets)
    }

    override func leftViewRect(forBounds bounds: CGRect) -> CGRect {
        CGRect(x: padding, y: (bounds.height - iconSize) / 2, width: iconSize, height: iconSize)
    }

    private func configureLeftSymbol() {
        guard let leftSymbol else {
            leftView = nil
            return
        }
        let imageView = UIImageView(image: UIImage(systemName: leftSymbol))
        imageView.tintColor = .blendMuted
        imageView.contentMode = .scaleAspectFit
        leftView = imageView
        leftViewMode = .always
    }
}
