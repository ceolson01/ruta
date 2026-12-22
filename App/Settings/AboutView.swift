import AppKit
import RutaFeatures
import SwiftUI

/// The About tab: identity, version, updates and the licenses Ruta ships with.
struct AboutView: View {
    @Environment(SoftwareUpdate.self) private var softwareUpdate

    var body: some View {
        ScrollView {
            VStack(spacing: Theme.Spacing.lg) {
                header
                licenses
            }
            .padding(Theme.Spacing.lg)
        }
        .onDisappear(perform: softwareUpdate.dismissResult)
    }

    /// App icon, name, version and tagline.
    private var header: some View {
        VStack(spacing: Theme.Spacing.xs) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 72, height: 72)
                .accessibilityHidden(true)
            Text("Ruta")
                .font(Theme.Typography.title)
                .foregroundStyle(Theme.text)
            Text(Self.versionLine)
                .font(Theme.Typography.caption)
                .foregroundStyle(.secondary)
            Text("Snap windows with a shortcut, or tile many of them into a tidy grid.")
                .font(Theme.Typography.body)
                .foregroundStyle(Theme.text)
                .multilineTextAlignment(.center)
                .padding(.top, Theme.Spacing.xs)
            UpdateStatusView(
                state: softwareUpdate.state, onCheck: softwareUpdate.check, onInstall: softwareUpdate.install
            )
            .padding(.top, Theme.Spacing.xs)
        }
    }

    /// The bundled licenses, each collapsed until opened.
    private var licenses: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            Text("Licenses").font(Theme.Typography.headline)
            ForEach(BundledLicense.all) { license in
                LicenseDisclosure(license: license)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "Version 1.0 (42)", read from the bundle.
    private static var versionLine: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "Version \(version) (\(build))"
    }
}

/// One license, collapsed until the reader asks for it.
private struct LicenseDisclosure: View {
    /// The license this row shows.
    let license: BundledLicense

    var body: some View {
        DisclosureGroup("\(license.name) (\(license.kind))") {
            ScrollView {
                Text(license.text())
                    .font(Theme.Typography.monospacedCaption)
                    .foregroundStyle(Theme.text)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(Theme.Spacing.sm)
            }
            .frame(height: 120)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.small))
        }
    }
}

#Preview("About, light") {
    AboutView()
        .previewEnvironment()
        .frame(width: Theme.settingsWidth, height: 460)
        .background(Theme.background)
}

#Preview("About, dark") {
    AboutView()
        .previewEnvironment()
        .frame(width: Theme.settingsWidth, height: 460)
        .background(Theme.background)
        .preferredColorScheme(.dark)
}
