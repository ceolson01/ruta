import Foundation

extension AppGroup {
    /// What a group without a name is called wherever groups are listed.
    public static let untitledName = "Untitled Group"

    /// The name to show for the group: its name, or ``untitledName`` when it
    /// has none.
    ///
    /// The menu, the Groups settings sidebar and the Shortcuts titles all use
    /// this, so they always agree. A name is allowed to be empty (the user
    /// may clear the field before typing a new one), but a menu item or a
    /// list row with no text would be invisible.
    public var displayName: String {
        let name = Self.cleanedName(name)
        return name.isEmpty ? Self.untitledName : name
    }

    /// `name` as the config stores it: without surrounding whitespace.
    ///
    /// ``RutaConfig/validated()`` applies this to every group, and the
    /// Groups editor uses it to tell its own typing (which may end in a
    /// space about to be followed by a word) from a change made elsewhere.
    public static func cleanedName(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
