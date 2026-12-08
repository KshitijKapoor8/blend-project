import UIKit

/// Two overlapping circles (the Blend logo / taste-match diagram).
class VennView: UIView {
    @IBInspectable var leftColor: UIColor = .blendMocha { didSet { setNeedsDisplay() } }
    @IBInspectable var rightColor: UIColor = .blendLatte { didSet { setNeedsDisplay() } }
    @IBInspectable var overlapColor: UIColor = .blendEspresso { didSet { setNeedsDisplay() } }

    override init(frame: CGRect) {
        super.init(frame: frame)
        setUp()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setUp()
    }

    private func setUp() {
        isOpaque = false
        contentMode = .redraw
    }

    override func draw(_ rect: CGRect) {
        // Circles overlap by 40% of their diameter, so the pair is 1.6 diameters wide.
        let diameter = min(bounds.height, bounds.width / 1.6)
        let originX = bounds.midX - diameter * 0.8
        let leftRect = CGRect(x: originX, y: bounds.midY - diameter / 2, width: diameter, height: diameter)
        let left = UIBezierPath(ovalIn: leftRect)
        let right = UIBezierPath(ovalIn: leftRect.offsetBy(dx: diameter * 0.6, dy: 0))

        leftColor.setFill()
        left.fill()
        rightColor.setFill()
        right.fill()

        UIGraphicsGetCurrentContext()?.saveGState()
        left.addClip()
        overlapColor.setFill()
        right.fill()
        UIGraphicsGetCurrentContext()?.restoreGState()
    }
}
