import AppKit
import KeyboardShortcuts
import RutaFeatures
import SwiftUI

/// The floating window the app picker lives in: a borderless panel that
/// takes typing without making Ruta the active app.
///
/// ## Why a non-activating panel
/// The picker is summoned over whatever the user is doing, and the tile
/// command it ends with works on the display of the *frontmost app's*
/// focused window. If showing the picker activated Ruta, that app would stop
/// being frontmost, and closing the picker would have to hand activation
/// back. `.nonactivatingPanel` lets the panel become the key window (so its
/// text field gets the typing) while the user's app stays active the whole
/// time. Ordering the panel out then returns key focus to that app's window
/// by itself.
///
/// ## Keys
/// Every key press reaches ``sendEvent(_:)`` before the view with focus.
/// The picker's own keys (``AppPickerKey``) go to ``keyHandler`` first,
/// along with what has focus (``AppPickerFocus``), and the picker's model
/// decides: the arrows and Escape always belong to the picker, so the field
/// editor never turns Escape into autocompletion, while Space and Return
/// belong to it only while a text field has focus, so a button reached with
/// Tab still presses with Space. Anything the handler declines, and every
/// key with Command, Control or Option held, goes on as usual, so editing
/// shortcuts like Command-A keep working.
final class AppPickerPanel: NSPanel {
    /// Decides what one of the picker's keys does, given what has focus.
    /// Returns true when it handled the key, false to let the view with
    /// focus have it.
    var keyHandler: ((AppPickerKey, AppPickerFocus) -> Bool)?

    /// Called when the panel stops being the key window: the user clicked
    /// another window or the desktop, or another app activated. The picker
    /// closes then, like a menu.
    var onResignKey: (() -> Void)?

    /// An empty, hidden panel. ``present(_:on:)`` gives it content and
    /// shows it.
    init() {
        // `.nonactivatingPanel` must be in the style mask from the start:
        // adding it later doesn't change how the window server treats the
        // window.
        super.init(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isFloatingPanel = true
        level = .floating
        // On every Space and over full-screen apps, left out of Mission
        // Control and the Command-` window cycle, like Spotlight.
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        // Panels hide when their app deactivates, by default. The picker
        // works over other apps while Ruta stays inactive, so the one rule
        // for closing it is losing key status (`resignKey()`).
        hidesOnDeactivate = false
        // The controller reuses the panel for every opening, so closing it
        // must never release it.
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        animationBehavior = .utilityWindow
        // Not shown, since there's no title bar, but VoiceOver reads it.
        title = String(localized: "Pick Apps to Tile")
    }

    /// Borderless windows can't become key by default. The picker must, so
    /// its text field receives the typing.
    override var canBecomeKey: Bool { true }

    /// Never the main window: it's a transient overlay, not a document.
    override var canBecomeMain: Bool { false }

    /// Shows `content`, sized to fit, centered on `screen`'s visible area,
    /// and makes the panel key.
    ///
    /// Each call installs a new hosting view, so every opening starts from
    /// fresh view state (focus, scroll position, icons) rather than whatever
    /// the last one left behind.
    ///
    /// - Parameters:
    ///   - content: The SwiftUI view to show. It draws its own rounded
    ///     backdrop: the panel itself is transparent.
    ///   - screen: Where to center the panel. Nil leaves it where it was.
    func present(_ content: some View, on screen: NSScreen?) {
        let hostingView = NSHostingView(rootView: content)
        contentView = hostingView
        setContentSize(hostingView.fittingSize)
        if let screen {
            setFrameOrigin(AppPickerPlacement.origin(for: frame.size, centeredIn: screen.visibleFrame))
        }
        makeKeyAndOrderFront(nil)
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, !isComposingText, let key = AppPickerKey(event),
            keyHandler?(key, focus) == true
        {
            return
        }
        super.sendEvent(event)
    }

    override func resignKey() {
        super.resignKey()
        onResignKey?()
    }

    /// Whether the focused text field holds unconfirmed input-method text,
    /// such as a half-typed Japanese word. Return and Space belong to the
    /// input method then, to confirm the text.
    private var isComposingText: Bool {
        (firstResponder as? NSTextView)?.hasMarkedText() == true
    }

    /// What has keyboard focus. A text field edits through the window's
    /// field editor, so while one has focus the field editor is the first
    /// responder; anything else means a button or another control has it.
    private var focus: AppPickerFocus {
        (firstResponder as? NSTextView)?.isFieldEditor == true ? .textField : .control
    }
}

extension AppPickerKey {
    /// The picker key `event` stands for, or nil for any other key and for
    /// keys pressed with Command, Control or Option, which are shortcuts for
    /// the text field or the app.
    ///
    /// Matches physical key codes, so it doesn't depend on the keyboard
    /// layout.
    init?(_ event: NSEvent) {
        let shortcutModifiers: NSEvent.ModifierFlags = [.command, .control, .option]
        guard event.modifierFlags.intersection(shortcutModifiers).isEmpty else { return nil }
        switch KeyboardShortcuts.Key(rawValue: Int(event.keyCode)) {
        case .upArrow: self = .up
        case .downArrow: self = .down
        case .space: self = .space
        case .return, .keypadEnter: self = .confirm
        case .escape: self = .cancel
        default: return nil
        }
    }
}
