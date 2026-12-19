import Foundation

/// A license bundled with the app, shown in the About tab.
struct BundledLicense: Identifiable {
    /// The name shown in the About tab.
    let name: String
    /// The SPDX-style kind, such as "MIT".
    let kind: String
    /// The file name without extension, in `Resources/Licenses`.
    let resource: String

    /// `Identifiable` conformance: resource names are unique.
    var id: String { resource }

    /// The licenses Ruta ships with.
    static let all = [
        BundledLicense(name: "Ruta", kind: "MIT", resource: "Ruta-LICENSE"),
        BundledLicense(name: "KeyboardShortcuts", kind: "MIT", resource: "KeyboardShortcuts-LICENSE"),
    ]

    /// The license text, or a short message when the file is missing.
    ///
    /// Xcode may copy resources flat or keep the `Licenses` folder, depending
    /// on how the folder is added to the target, so both places are tried.
    func text(in bundle: Bundle = .main) -> String {
        let url =
            bundle.url(forResource: resource, withExtension: "txt")
            ?? bundle.url(forResource: resource, withExtension: "txt", subdirectory: "Licenses")
        guard let url, let text = try? String(contentsOf: url, encoding: .utf8) else {
            return "The license text for \(name) could not be found in this build."
        }
        return text
    }
}
