import UIKit

/// Serif page titles in the native navigation bar — Android's serif titles,
/// without replacing the bar.
///
/// The bar is the system's, so it keeps its back gesture, large-title
/// collapse and Liquid Glass; only the title font changes. Set once at launch
/// through the appearance proxy rather than per screen, so a screen cannot
/// forget it.
enum NavigationBarAppearance {

    static func apply() {
        let bar = UINavigationBar.appearance()
        bar.largeTitleTextAttributes = [.font: serif(.largeTitle)]
        bar.titleTextAttributes = [.font: serif(.headline)]
    }

    /// New York at the style's default size, scaled through `UIFontMetrics`
    /// so the title still follows Dynamic Type — a font read from the
    /// preferred descriptor at launch would be frozen at the launch size.
    private static func serif(_ style: UIFont.TextStyle) -> UIFont {
        let defaultSize = UITraitCollection(preferredContentSizeCategory: .large)
        let base =
            UIFontDescriptor
            .preferredFontDescriptor(withTextStyle: style, compatibleWith: defaultSize)
            .addingAttributes([.traits: [UIFontDescriptor.TraitKey.weight: UIFont.Weight.semibold]])
        let descriptor = base.withDesign(.serif) ?? base
        return UIFontMetrics(forTextStyle: style).scaledFont(for: UIFont(descriptor: descriptor, size: 0))
    }
}
