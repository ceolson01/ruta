/// A key the picker acts on itself, before the view with focus sees it.
///
/// The app's panel turns key presses into these, and
/// ``AppPickerModel/press(_:in:)`` decides what each one does, so the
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
    /// Escape: stop naming a group, clear the filter, or close.
    case cancel
}

/// What has keyboard focus in the picker when a key is pressed.
///
/// Space means "check" only while the user is typing in a field. When a
/// button has focus instead, Space presses it, as everywhere else in macOS.
/// Return always belongs to the picker: macOS sends Return to a window's
/// default button, not to the focused one.
public enum AppPickerFocus: Hashable, Sendable {
    /// A text field: the search field, or the group name field while a group
    /// is being named. Also used when nothing has focus, so the picker's
    /// keys still work.
    case textField
    /// Anything else, usually a button the user reached with Tab while Full
    /// Keyboard Access is on.
    case control
}
