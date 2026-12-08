import UIKit

/// Label with padding, used for chips/tags.
class PaddedLabel: UILabel {
    @IBInspectable var horizontalPadding: CGFloat = 8
    @IBInspectable var verticalPadding: CGFloat = 4

    private var insets: UIEdgeInsets {
        UIEdgeInsets(top: verticalPadding, left: horizontalPadding, bottom: verticalPadding, right: horizontalPadding)
    }

    override func drawText(in rect: CGRect) {
        super.drawText(in: rect.inset(by: insets))
    }

    override var intrinsicContentSize: CGSize {
        let size = super.intrinsicContentSize
        return CGSize(width: size.width + horizontalPadding * 2, height: size.height + verticalPadding * 2)
    }
}
