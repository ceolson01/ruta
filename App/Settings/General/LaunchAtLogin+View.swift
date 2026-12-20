import AppKit
import RutaFeatures
import SwiftUI

extension LaunchAtLogin {
    /// The switch as a binding: it shows ``isOn``, and flipping it calls
    /// ``setOn(_:)``, which shows the change right away and carries it out.
    var isOnBinding: Binding<Bool> {
        Binding(get: { self.isOn }, set: { self.setOn($0) })
    }
}

extension View {
    /// Reads Ruta's login item status again when this view appears and
    /// whenever Ruta becomes the active app.
    ///
    /// macOS doesn't say when the user changes Login Items in System
    /// Settings, so these are the moments to look: a view showing the
    /// setting has just come up, or the user has just come back to Ruta,
    /// often from System Settings. Applied to every view that shows the
    /// setting, which is all that needs it current.
    func refreshesLaunchAtLogin(_ launchAtLogin: LaunchAtLogin) -> some View {
        self
            .onAppear { launchAtLogin.refresh() }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                launchAtLogin.refresh()
            }
    }
}
