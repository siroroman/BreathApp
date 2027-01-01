import Testing
import UIKit

@testable import Breathnest

/// Text needs 4.5:1, shapes and rings 3:1 (phone-design.md, Colours), and Increase Contrast makes fg2, outline and
/// ring one step stronger.
@MainActor
@Suite struct ContrastColorTests {
    private func luminance(_ name: String, _ style: UIUserInterfaceStyle,
                           _ contrast: UIAccessibilityContrast) -> Double
    {
        let traits = UITraitCollection { traits in
            traits.userInterfaceStyle = style
            traits.accessibilityContrast = contrast
        }
        guard let color = UIColor(named: name, in: .main, compatibleWith: traits) else {
            Issue.record("No colour \(name)")
            return 0
        }
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        color.resolvedColor(with: traits).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        func linear(_ part: CGFloat) -> Double {
            let value = Double(part)
            return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    private func ratio(_ name: String, _ style: UIUserInterfaceStyle, _ contrast: UIAccessibilityContrast) -> Double {
        let first = luminance(name, style, contrast)
        let second = luminance("bg", style, contrast)
        return (max(first, second) + 0.05) / (min(first, second) + 0.05)
    }

    @Test(arguments: [UIUserInterfaceStyle.light, .dark])
    func textAndShapesStandOutFromTheBackground(style: UIUserInterfaceStyle) {
        for contrast in [UIAccessibilityContrast.normal, .high] {
            #expect(ratio("fg", style, contrast) >= 4.5)
            #expect(ratio("fg2", style, contrast) >= 4.5)
            #expect(ratio("ring", style, contrast) >= 3)
            #expect(ratio("outline", style, contrast) >= 3)
        }
    }

    @Test(arguments: ["fg2", "outline", "ring"], [UIUserInterfaceStyle.light, .dark])
    func increaseContrastMakesTheColourStronger(name: String, style: UIUserInterfaceStyle) {
        #expect(ratio(name, style, .high) > ratio(name, style, .normal))
    }
}
