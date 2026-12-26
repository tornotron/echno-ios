import CoreGraphics

/// Whether a list and the item chosen from it are shown side by side.
///
/// Decided by the room there is, never by the device: an iPad window can be as
/// narrow as a phone.
public enum ListDetailLayout: Sendable, Hashable {
    /// The item opens over the list.
    case stacked
    /// The list on the leading side, the item beside it.
    case sideBySide

    /// Room for a list and a page worth reading beside it. Less than the
    /// window: the side rail takes its share first.
    static let minimumWidth: CGFloat = 700

    /// Keeps a large phone on its side, which is wide but short, as it was.
    static let minimumHeight: CGFloat = 600

    public init(width: CGFloat, height: CGFloat) {
        self = width >= Self.minimumWidth && height >= Self.minimumHeight ? .sideBySide : .stacked
    }
}
