import AppKit
import SwiftUI

/// A list of the apps running now, to choose one by clicking it.
///
/// The list is read once, when the picker appears: it's a snapshot for a
/// short interaction, so nothing needs to watch for apps launching.
struct RunningAppsPicker: View {
    /// A running app that has a bundle identifier, so it can be ignored.
    private struct Candidate: Identifiable {
        let bundleID: String
        let name: String
        let icon: NSImage?
        var id: String { bundleID }
    }

    /// Bundle identifiers to leave out, such as apps already ignored.
    let excluding: Set<String>
    /// Called with the chosen app's bundle identifier.
    let onSelect: (String) -> Void

    @State private var candidates: [Candidate] = []

    var body: some View {
        List(candidates) { app in
            Button {
                onSelect(app.bundleID)
            } label: {
                Label {
                    Text(app.name)
                } icon: {
                    if let icon = app.icon {
                        Image(nsImage: icon).resizable().frame(width: 20, height: 20)
                    }
                }
            }
            .buttonStyle(.plain)
        }
        .overlay {
            if candidates.isEmpty {
                Text("No other apps are running.")
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 260, height: 300)
        .onAppear { candidates = Self.runningCandidates(excluding: excluding) }
    }

    /// The regular (Dock) apps that have a bundle identifier, by name.
    /// Ruta itself is left out: it never moves its own windows anyway.
    private static func runningCandidates(excluding: Set<String>) -> [Candidate] {
        NSWorkspace.shared.runningApplications.compactMap { app in
            guard app.activationPolicy == .regular,
                let bundleID = app.bundleIdentifier,
                bundleID != Bundle.main.bundleIdentifier,
                !excluding.contains(bundleID)
            else { return nil }
            return Candidate(bundleID: bundleID, name: app.localizedName ?? bundleID, icon: app.icon)
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

#Preview("Running apps") {
    RunningAppsPicker(excluding: []) { _ in }
}
