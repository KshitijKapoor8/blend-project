import UIKit

/// VoiceOver moves one 5% survey step instead of rounding away a fractional increment.
final class ImportanceSlider: UISlider {
    override func accessibilityIncrement() {
        value = min(maximumValue, value + 5)
        sendActions(for: .valueChanged)
    }
    override func accessibilityDecrement() {
        value = max(minimumValue, value - 5)
        sendActions(for: .valueChanged)
    }
}
