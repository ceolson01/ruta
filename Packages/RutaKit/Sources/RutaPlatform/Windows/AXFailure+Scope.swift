extension AXFailure {
    /// How much a failed Accessibility call rules out.
    ///
    /// Reading or moving windows makes many calls per app. When one fails, the
    /// right reaction depends on what the failure says about the rest: a
    /// missing attribute only affects that value, a closed window only that
    /// window, but a hung app will make every further call wait out the
    /// messaging timeout, so Ruta stops talking to it.
    enum Scope: Hashable, Sendable {
        /// Only this attribute: the app doesn't support it or refused the value.
        case attribute
        /// The whole element: the window closed while Ruta was reading it.
        case element
        /// Every element of the app: it isn't answering, or it refuses Ruta's
        /// requests (Accessibility is allowed for some apps only, or was
        /// revoked).
        case application
    }

    /// How much this failure rules out. See ``Scope``.
    var scope: Scope {
        switch self {
        case .notTrusted, .appUnresponsive: .application
        case .elementGone: .element
        case .unsupported, .illegalArgument, .other: .attribute
        }
    }
}
