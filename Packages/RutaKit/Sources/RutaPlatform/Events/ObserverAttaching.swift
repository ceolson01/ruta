/// Carries out ``ObserverAttachmentPolicy``'s decisions on the AX thread.
///
/// ``ApplicationObserverPool`` is the real one. ``SystemEventMonitor`` holds
/// it through this protocol so that its tests can record the decisions
/// instead of attaching real `AXObserver`s, which would need Accessibility
/// permission and real apps.
@AXActor
protocol ObserverAttaching: AnyObject, Sendable {
    /// Attaches or detaches observers as `action` says.
    func apply(_ action: ObserverAttachmentPolicy.Action)
}
