import RutaCore

extension AXElement {
    /// The element for an app whose windows Ruta is about to read or move,
    /// with a messaging timeout set.
    ///
    /// Each Accessibility call blocks until the app answers. The default
    /// timeout is several seconds, so one hung app would freeze every
    /// command. With a short timeout, a hung app fails fast with
    /// ``AXFailure/appUnresponsive`` and Ruta skips it.
    ///
    /// Elements aren't cached between commands, so this runs for every
    /// command. Creating the element and setting its timeout don't talk to
    /// the app, so that costs nothing.
    @AXActor
    static func windowOwner(pid: ProcessID, messagingTimeout: Float) throws(AXFailure) -> AXElement {
        let element = AXElement.application(pid: pid)
        try element.setMessagingTimeout(messagingTimeout)
        return element
    }
}
