import RutaCore

@testable import RutaPlatform

extension WorkspaceApplication {
    /// A made-up running app. Regular and visible unless the test says otherwise.
    static func fixture(
        pid: ProcessID,
        name: String,
        bundleID: String? = nil,
        isRegular: Bool = true,
        isHidden: Bool = false
    ) -> WorkspaceApplication {
        WorkspaceApplication(pid: pid, bundleID: bundleID, name: name, isRegular: isRegular, isHidden: isHidden)
    }

    /// The workspace entry for a RutaCore app, regular and visible unless the
    /// test says otherwise.
    static func fixture(
        _ app: RunningApplication,
        isRegular: Bool = true,
        isHidden: Bool = false
    ) -> WorkspaceApplication {
        fixture(pid: app.pid, name: app.name, bundleID: app.bundleID, isRegular: isRegular, isHidden: isHidden)
    }
}
