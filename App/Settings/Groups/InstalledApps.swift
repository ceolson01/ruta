import AppKit
import RutaCore

/// An app the user can add to a group: who it is and where it lives.
nonisolated struct InstalledApp: Identifiable, Hashable, Sendable {
    /// What a group stores.
    let identity: AppIdentity
    /// The app bundle, used to fetch its icon.
    let url: URL

    /// `Identifiable` conformance: bundle identifiers are unique per app.
    var id: String { identity.bundleID }
}

/// Finds the apps offered in the "Add Apps" sheet: the regular apps running
/// now, and everything in `/Applications` and `~/Applications`.
enum InstalledApps {
    /// The folders searched for installed apps.
    private static var applicationFolders: [URL] {
        [
            URL(filePath: "/Applications", directoryHint: .isDirectory),
            FileManager.default.homeDirectoryForCurrentUser
                .appending(path: "Applications", directoryHint: .isDirectory),
        ]
    }

    /// Running regular apps first, then installed apps, without repeating a
    /// bundle identifier, sorted by name within each part.
    ///
    /// Reading the folders is file I/O, so it runs off the main actor
    /// (`@concurrent`); only the running-app list needs the main actor.
    static func discover() async -> [InstalledApp] {
        let running = runningApps()
        let installed = await installedApps(in: applicationFolders)
        var seen = Set<String>()
        return (running + installed).filter { seen.insert($0.id).inserted }
    }

    /// Regular (Dock-visible) apps that are running, sorted by name.
    private static func runningApps() -> [InstalledApp] {
        NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { app in
                guard let url = app.bundleURL, let bundleID = app.bundleIdentifier else { return nil }
                let name = app.localizedName ?? url.deletingPathExtension().lastPathComponent
                return InstalledApp(identity: AppIdentity(bundleID: bundleID, name: name), url: url)
            }
            .sorted(by: byName)
    }

    /// The `.app` bundles directly inside `folders` and one level below
    /// them (such as `/Applications/Utilities`), sorted by name.
    @concurrent
    private static func installedApps(in folders: [URL]) async -> [InstalledApp] {
        let fileManager = FileManager.default
        var found: [InstalledApp] = []
        for folder in folders {
            let contents =
                (try? fileManager.contentsOfDirectory(
                    at: folder, includingPropertiesForKeys: [.isDirectoryKey],
                    options: [.skipsHiddenFiles])) ?? []
            for url in contents {
                if url.pathExtension == "app" {
                    found.append(contentsOf: app(at: url))
                } else if (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                    let nested =
                        (try? fileManager.contentsOfDirectory(
                            at: url, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
                    for candidate in nested where candidate.pathExtension == "app" {
                        found.append(contentsOf: app(at: candidate))
                    }
                }
            }
        }
        return found.sorted(by: byName)
    }

    /// The app in the bundle at `url`, or nothing if it isn't a readable bundle
    /// with an identifier.
    private nonisolated static func app(at url: URL) -> [InstalledApp] {
        guard let bundle = Bundle(url: url), let bundleID = bundle.bundleIdentifier else { return [] }
        let name =
            (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
            ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
            ?? url.deletingPathExtension().lastPathComponent
        return [InstalledApp(identity: AppIdentity(bundleID: bundleID, name: name), url: url)]
    }

    /// Orders apps by name, ignoring case and accents.
    private nonisolated static func byName(_ lhs: InstalledApp, _ rhs: InstalledApp) -> Bool {
        lhs.identity.name.localizedStandardCompare(rhs.identity.name) == .orderedAscending
    }
}
