import Testing

@testable import RutaFeatures

@Suite("Hotkey clashes")
struct HotkeyClashesTests {
    /// A hotkey the test can name. Like the app's entries, it's identified
    /// by a stable id, and its title can change (a renamed group).
    struct Hotkey: Identifiable, Equatable {
        let id: String
        var title: String
    }

    /// A key combination: a plain value standing in for KeyboardShortcuts'.
    typealias Shortcut = String

    let left = Hotkey(id: "snap-left-half", title: "Left Half")
    let undo = Hotkey(id: "undo", title: "Undo Last Layout")
    let clearMarks = Hotkey(id: "clear-marks", title: "Clear Marks")
    let coding = Hotkey(id: "tile-group-1", title: "Coding")
    let reading = Hotkey(id: "tile-group-2", title: "Reading")

    // MARK: Recording

    @Test("A combination another hotkey uses names that hotkey")
    func usedByAnother() {
        let clashes = HotkeyClashes<Hotkey, Shortcut>([(left, "⌃⌥←"), (undo, "⌃⌥Z"), (coding, "⌃⌥1")])
        #expect(clashes.hotkey(using: "⌃⌥Z", except: coding.id) == undo)
        #expect(clashes.hotkey(using: "⌃⌥1", except: left.id) == coding)
    }

    @Test("A free combination clashes with nothing, and a hotkey without one never matches")
    func free() {
        let clashes = HotkeyClashes<Hotkey, Shortcut>([(left, "⌃⌥←"), (clearMarks, nil)])
        #expect(clashes.hotkey(using: "⌃⌥X", except: left.id) == nil)
        #expect(clashes.hotkey(using: "⌃⌥X") == nil)
    }

    @Test("Recording a hotkey's own combination again is no clash, even after a rename")
    func ownCombination() {
        let renamed = Hotkey(id: coding.id, title: "Code")
        let clashes = HotkeyClashes<Hotkey, Shortcut>([(left, "⌃⌥←"), (renamed, "⌃⌥1")])
        #expect(clashes.hotkey(using: "⌃⌥1", except: coding.id) == nil)
    }

    @Test("Without a hotkey to leave out, any use is a clash, as when offering a new group a default")
    func noneLeftOut() {
        let clashes = HotkeyClashes<Hotkey, Shortcut>([(left, "⌃⌥←"), (coding, "⌃⌥1")])
        #expect(clashes.hotkey(using: "⌃⌥1") == coding)
    }

    // MARK: Restoring defaults

    @Test("Restoring defaults clears every other hotkey that uses one of them, in snapshot order")
    func restoreClearsClashes() {
        let clashes = HotkeyClashes<Hotkey, Shortcut>([
            (left, "⌃⌥L"), (undo, nil), (coding, "⌃⌥Z"), (reading, "⌃⌥←"),
        ])
        let cleared = clashes.hotkeysClashing(afterRestoring: [(left.id, "⌃⌥←"), (undo.id, "⌃⌥Z")])
        #expect(cleared == [coding, reading])
    }

    @Test("A restored hotkey is never cleared, whatever it uses now")
    func restoredNeverCleared() {
        // The user swapped two built-in combinations; restoring swaps them back.
        let right = Hotkey(id: "snap-right-half", title: "Right Half")
        let clashes = HotkeyClashes<Hotkey, Shortcut>([(left, "⌃⌥→"), (right, "⌃⌥←")])
        let cleared = clashes.hotkeysClashing(afterRestoring: [(left.id, "⌃⌥←"), (right.id, "⌃⌥→")])
        #expect(cleared.isEmpty)
    }

    @Test("A hotkey restored to no default frees its combination rather than taking one")
    func restoredToNothing() {
        let clashes = HotkeyClashes<Hotkey, Shortcut>([(clearMarks, "⌃⌥C"), (coding, "⌃⌥C"), (reading, nil)])
        #expect(clashes.hotkeysClashing(afterRestoring: [(clearMarks.id, nil)]).isEmpty)
    }

    @Test("Hotkeys on combinations no default uses keep them")
    func unrelatedKept() {
        let clashes = HotkeyClashes<Hotkey, Shortcut>([(left, "⌃⌥←"), (coding, "⌃⌥1"), (reading, "⌃⌥2")])
        #expect(clashes.hotkeysClashing(afterRestoring: [(left.id, "⌃⌥←")]).isEmpty)
    }
}
