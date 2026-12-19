/// A key the picker acts on itself, before the text field with focus sees it.
///
/// The app's panel turns key presses into these, and
/// ``AppPickerModel/press(_:)`` decides what each one does, so the
/// decision stays free of AppKit and is tested here.
public enum AppPickerKey: Hashable, Sendable {
    /// The up arrow: highlight the app above.
    case up
    /// The down arrow: highlight the app below.
    case down
    /// Space: check or uncheck the highlighted app.
    case space
    /// Return or Enter: tile, or save the group being named.
    case confirm
    /// Escape: close, or stop naming a group.
    case cancel
}
