import SwiftUI

/// The shared look of a Settings tab that is not built yet: a grouped form
/// with a heading, a short description and the list of things coming.
///
/// Wave 2 replaces each placeholder's body with real controls; the tab
/// views keep their names.
struct SettingsPlaceholderPane: View {
    let title: String
    let summary: String
    let upcoming: [String]

    var body: some View {
        Form {
            Section {
                Text(summary)
                    .font(Theme.Typography.body)
                    .foregroundStyle(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
            } header: {
                Text(title).font(Theme.Typography.headline)
            }

            Section("Coming soon") {
                ForEach(upcoming, id: \.self) { item in
                    Label(item, systemImage: "circle.dotted")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }
}
