import AppKit
import RutaCore

/// Finds the apps Settings offers to add to a group or to ignore: the
/// regular apps running now and every app installed in an Applications
/// folder.
///
/// Ruta itself is never offered: it doesn't move its own windows, so
/// there's nothing to group or ignore.
enum InstalledApps {
    /// The regular (Dock) apps running now, sorted by name.
    ///
    /// The Ignored Apps picker lists these alone; the Add Apps sheet puts
    /// them first.
    static func running() -> [AppIdentity] {
        let ownBundleID = Bundle.main.bundleIdentifier
        return NSWorkspace.shared.runningApplications
            .compactMap { app in
                guard app.activationPolicy == .regular, let bundleID = app.bundleIdentifier, bundleID != ownBundleID
                else { return nil }
                return AppIdentity(bundleID: bundleID, name: app.localizedName ?? bundleID)
            }
            .sorted(by: byName)
    }

    /// Running apps first, then installed apps, without repeating a bundle
    /// identifier, sorted by name within each part.
    ///
    /// Reading the folders is file I/O, so it runs off the main actor
    /// (`@concurrent`); only the running-app list needs the main actor.
    static func discover() async -> [AppIdentity] {
        let ownBundleID = Bundle.main.bundleIdentifier
        let installed = await installedApps(in: applicationFolders)
        var seen = Set<String>()
        return (running() + installed).filter { app in
            app.bundleID != ownBundleID && seen.insert(app.bundleID).inserted
        }
    }

    /// The app in the bundle at `url`, named as Finder names it, or nil if
    /// it isn't a readable bundle with an identifier.
    ///
    /// The Add Apps sheet names the apps it finds this way, and
    /// ``AppIconProvider`` names an app it looks up by bundle identifier
    /// this way too, so an app has the same name in every list.
    nonisolated static func app(at url: URL) -> AppIdentity? {
        guard let bundle = Bundle(url: url), let bundleID = bundle.bundleIdentifier else { return nil }
        // `object(forInfoDictionaryKey:)` returns the localized value.
        let name =
            (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
            ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
            ?? url.deletingPathExtension().lastPathComponent
        return AppIdentity(bundleID: bundleID, name: name)
    }

    /// The folders searched for installed apps: macOS's Applications folders
    /// for the user, the Mac and the system, plus `/System/Applications`.
    ///
    /// The apps that come with macOS (Terminal, Notes, Mail, …) are on the
    /// read-only system volume, in `/System/Applications` and a cryptex for
    /// Safari, not in `/Applications`: Finder shows the folders merged, but
    /// listing `/Applications` doesn't return them. The system domain's
    /// search path names both today. `/System/Applications` is added by
    /// path as well, so the system's own apps stay on offer even if that
    /// search path changes; a folder already listed isn't read twice.
    private static var applicationFolders: [URL] {
        let searchPath = FileManager.default.urls(
            for: .applicationDirectory, in: [.userDomainMask, .localDomainMask, .systemDomainMask])
        let systemApps = URL(filePath: "/System/Applications", directoryHint: .isDirectory)
        var seen = Set<URL>()
        return (searchPath + [systemApps]).filter { seen.insert($0.standardizedFileURL).inserted }
    }

    /// The `.app` bundles directly inside `folders` and one level below
    /// them (such as `/Applications/Utilities` and
    /// `/System/Applications/Utilities`), sorted by name.
    @concurrent
    private static func installedApps(in folders: [URL]) async -> [AppIdentity] {
        let fileManager = FileManager.default
        var bundles: [URL] = []
        for folder in folders {
            let contents =
                (try? fileManager.contentsOfDirectory(
                    at: folder, includingPropertiesForKeys: [.isDirectoryKey],
                    options: [.skipsHiddenFiles])) ?? []
            for url in contents {
                if url.pathExtension == "app" {
                    bundles.append(url)
                } else if (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                    let nested =
                        (try? fileManager.contentsOfDirectory(
                            at: url, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
                    bundles.append(contentsOf: nested.filter { $0.pathExtension == "app" })
                }
            }
        }
        return bundles.compactMap(app(at:)).sorted(by: byName)
    }

    /// Orders apps by name, ignoring case and accents.
    private nonisolated static func byName(_ lhs: AppIdentity, _ rhs: AppIdentity) -> Bool {
        lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
    }
}
