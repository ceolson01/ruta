// Sample data for the app picker's previews. Nothing here is used in the
// running app: the controller fills the model from the real windows.

import RutaFeatures

extension PickableApp {
    /// Apps that come with macOS, so their real icons show in previews.
    static let samples: [PickableApp] = [
        PickableApp(bundleID: "com.apple.Safari", name: "Safari", windowCount: 3),
        PickableApp(bundleID: "com.apple.Terminal", name: "Terminal", windowCount: 2),
        PickableApp(bundleID: "com.apple.Notes", name: "Notes", windowCount: 1),
        PickableApp(bundleID: "com.apple.mail", name: "Mail", windowCount: 2),
        PickableApp(bundleID: "com.apple.finder", name: "Finder", windowCount: 4),
        PickableApp(bundleID: "com.apple.Preview", name: "Preview", windowCount: 1),
        PickableApp(bundleID: "com.apple.MobileSMS", name: "Messages", windowCount: 1),
        PickableApp(bundleID: "com.apple.iCal", name: "Calendar", windowCount: 1),
        PickableApp(bundleID: "com.apple.TextEdit", name: "TextEdit", windowCount: 5),
    ]
}

extension AppPickerModel {
    /// A model in a given state, for previews.
    ///
    /// - Parameters:
    ///   - phase: How far loading got. `apps` are offered only when
    ///     ``Phase/ready``.
    ///   - apps: The apps on offer.
    ///   - checked: The apps to check, in order.
    ///   - query: The filter.
    ///   - groupName: When given, a group of the checked apps is being
    ///     named, and this has been typed so far.
    static func preview(
        phase: Phase = .ready, apps: [PickableApp] = PickableApp.samples, checked: [PickableApp.ID] = [],
        query: String = "", groupName: String? = nil
    ) -> AppPickerModel {
        let model = AppPickerModel(checkedIDs: checked)
        switch phase {
        case .loading: break
        case .accessMissing: model.showAccessMissing()
        case .ready: model.showApps(apps)
        }
        model.query = query
        if let groupName {
            model.beginNamingGroup()
            model.groupName = groupName
        }
        return model
    }
}

extension AppPickerActions {
    /// Buttons that do nothing, for previews.
    static let preview = AppPickerActions(tile: {}, saveGroup: {})
}
