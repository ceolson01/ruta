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
/// editor never turns Escape into autocompletion. Return always confirms.
/// Space belongs to the picker only while a text field has focus, so a
/// button reached with Tab still presses with Space. Anything the handler declines, and every
/// key with Command, Control or Option held, goes on as usual.
///
/// Keys with Command meet Ruta's main menu first, which the picker mostly
/// keeps them away from: see ``performKeyEquivalent(with:)``.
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
            center(on: screen)
        }
        makeKeyAndOrderFront(nil)
    }

    /// Centers the panel on `screen`'s visible area, keeping its size.
    func center(on screen: NSScreen) {
        setFrameOrigin(AppPickerPlacement.origin(for: frame.size, centeredIn: screen.visibleFrame))
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, !isComposingText, let key = AppPickerKey(event),
            keyHandler?(key, focus) == true
        {
            return
        }
        super.sendEvent(event)
    }

    /// Keeps Ruta's main menu out of the picker, except for text editing.
    ///
    /// AppKit offers a key press with Command to the key window first, then
    /// to the main menu, and only then delivers it as an ordinary key press.
    /// The picker never activates Ruta, so the user believes they're typing
    /// over their own app. Yet Ruta's main menu would still take Command-Q
    /// (quitting Ruta, and every hotkey with it), Command-H (hiding Ruta,
    /// and the picker with it) or Command-, (opening Settings). So:
    /// - A shortcut of the picker's own views, such as Command-S for "Save
    ///   as Group…", works as usual (`super`).
    /// - The keys the text fields need go on as usual
    ///   (`isTextEditingShortcut`).
    /// - Any other key with Command stops here: returning true tells AppKit
    ///   it has been handled, so the main menu never sees it. The fields have
    ///   no use for those keys, and one nobody handles would only beep.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if super.performKeyEquivalent(with: event) {
            return true
        }
        return event.modifierFlags.contains(.command) && !event.isTextEditingShortcut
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
    /// responder. When the panel itself is first responder nothing has
    /// focus, and the picker keeps its keys; anything else is a control.
    private var focus: AppPickerFocus {
        if firstResponder === self || (firstResponder as? NSTextView)?.isFieldEditor == true {
            return .textField
        }
        return .control
    }
}

extension NSEvent {
    /// Whether the focused text field needs this key with Command, so the
    /// picker lets it reach the main menu and the field: an Edit menu
    /// shortcut, or a key that moves through or deletes text.
    fileprivate var isTextEditingShortcut: Bool {
        isEditMenuShortcut || movesThroughText
    }

    /// Command-A, C, V, X and Z (select all, copy, paste, cut, undo) and
    /// Shift-Command-Z (redo). The Edit menu sends these to the focused
    /// field, which has no other way to do them.
    ///
    /// Matched by character, not key code, because that's how the menu
    /// matches its shortcuts, whatever the keyboard layout.
    private var isEditMenuShortcut: Bool {
        guard let key = charactersIgnoringModifiers?.lowercased() else { return false }
        switch modifierFlags.intersection([.command, .shift, .option, .control]) {
        case .command: return ["a", "c", "v", "x", "z"].contains(key)
        case [.command, .shift]: return key == "z"
        default: return false
        }
    }

    /// The arrows, Delete, Forward Delete, Home, End, Page Up and Page Down.
    /// With Command they move to the start or end of the text, select to it
    /// with Shift, or delete to it. No menu uses them: the main menu passes
    /// them on, and the field handles them as ordinary key presses.
    private var movesThroughText: Bool {
        switch KeyboardShortcuts.Key(rawValue: Int(keyCode)) {
        case .leftArrow, .rightArrow, .upArrow, .downArrow, .delete, .deleteForward, .home, .end, .pageUp,
            .pageDown:
            true
        default: false
        }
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
