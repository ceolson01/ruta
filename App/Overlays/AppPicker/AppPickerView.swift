import RutaFeatures
import SwiftUI

/// What the picker's buttons do beyond changing the model.
///
/// ``AppPickerController`` supplies these, so the views know nothing about
/// panels, commands or the config. Return and the Tile button end up in the
/// same place.
struct AppPickerActions {
    /// Tiles ``AppPickerModel/appsToTile`` and closes the picker.
    let tile: () -> Void
    /// Saves the group being named (``AppPickerModel/finishNamingGroup()``).
    let saveGroup: () -> Void
}

/// The picker's two text fields, so keyboard focus can move between them.
nonisolated enum AppPickerField: Hashable {
    /// The filter at the top.
    case search
    /// The name of a new group, in the footer.
    case groupName
}

/// The content of the app picker panel: a search field, the apps, and the
/// footer with the actions.
///
/// Keys don't come through SwiftUI: ``AppPickerPanel`` hands the picker's
/// keys to the model before the focused view sees them. This view keeps
/// focus in the field that should get the typing: the search field, or the
/// group name while one is being typed.
///
/// The size is fixed, so the panel never resizes as the list filters. The
/// panel is transparent and the view draws its own rounded backdrop.
struct AppPickerView: View {
    /// The panel's size.
    static let size = CGSize(width: 460, height: 440)

    @Bindable var model: AppPickerModel
    let actions: AppPickerActions

    /// Icons for this opening of the picker (see ``AppIconProvider``).
    @State private var icons = AppIconProvider()
    @FocusState private var focusedField: AppPickerField?
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(spacing: 0) {
            searchField
            Divider()
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            AppPickerFooter(model: model, actions: actions, focusedField: $focusedField)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .background {
            AppPickerBackground()
            // A wash of the page colour, so the panel carries Ruta's
            // palette rather than the system's neutral grey.
            Theme.background.opacity(0.35)
        }
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(.separator)
        }
        .tint(Theme.accent)
        // The panel is reused with new content for each opening, so focus
        // is set when the content appears, not only when the window first
        // does (which is all `defaultFocus` promises).
        .defaultFocus($focusedField, .search)
        .onAppear {
            focusedField = .search
        }
        .onChange(of: model.isNamingGroup) { _, isNaming in
            focusedField = isNaming ? .groupName : .search
        }
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: AppPickerBackground.cornerRadius, style: .continuous)
    }

    // MARK: Search

    private var searchField: some View {
        HStack(spacing: Theme.Spacing.xs) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("Filter Apps", text: $model.query, prompt: Text("Filter apps · Space checks · Return tiles"))
                .textFieldStyle(.plain)
                .font(Theme.Typography.headline)
                .foregroundStyle(Theme.text)
                .focused($focusedField, equals: .search)
                // While a group is named, keys belong to the name field.
                .disabled(model.isNamingGroup)
        }
        .padding(Theme.Spacing.md)
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            ProgressView("Reading windows…")
                .controlSize(.small)
        case .accessMissing:
            ContentUnavailableView {
                Label("Ruta Can't See Your Windows", systemImage: "lock")
            } description: {
                Text("Allow Ruta under Accessibility in System Settings, then open the picker again.")
            } actions: {
                Button("Open Privacy Settings") {
                    if let url = AccessibilityOnboardingView.privacySettingsURL {
                        openURL(url)
                    }
                }
            }
        case .ready where model.apps.isEmpty:
            ContentUnavailableView(
                "Nothing to Tile", systemImage: "macwindow",
                description: Text(
                    "No app has a window Ruta can arrange on this display. Minimized windows, windows on other Spaces, hidden apps and ignored apps aren't listed."
                ))
        case .ready where model.visibleApps.isEmpty:
            ContentUnavailableView.search(text: model.query)
        case .ready:
            appList
        }
    }

    /// The apps, scrolled so the highlighted one stays in view as the arrow
    /// keys move it.
    private var appList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: Theme.Spacing.xxs) {
                    ForEach(model.visibleApps) { app in
                        Button {
                            model.toggle(app.id)
                        } label: {
                            AppPickerRow(
                                app: app, icon: icons.icon(forBundleID: app.bundleID),
                                checkPosition: model.checkPosition(of: app.id),
                                isHighlighted: app.id == model.highlightedID)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(Theme.Spacing.xs)
            }
            .onChange(of: model.highlightedID) { _, highlightedID in
                if let highlightedID {
                    proxy.scrollTo(highlightedID)
                }
            }
        }
    }
}

private let checkedSamples = ["com.apple.Terminal", "com.apple.Safari"]

#Preview("Apps") {
    AppPickerView(model: .preview(checked: checkedSamples), actions: .preview)
}

#Preview("Apps, dark") {
    AppPickerView(model: .preview(checked: checkedSamples), actions: .preview)
        .preferredColorScheme(.dark)
}

#Preview("Filtered") {
    AppPickerView(model: .preview(query: "e"), actions: .preview)
}

#Preview("No match, dark") {
    AppPickerView(model: .preview(query: "Photoshop"), actions: .preview)
        .preferredColorScheme(.dark)
}

#Preview("Naming a group") {
    AppPickerView(model: .preview(checked: checkedSamples, groupName: "Coding"), actions: .preview)
}

#Preview("Loading") {
    AppPickerView(model: .preview(phase: .loading), actions: .preview)
}

#Preview("No access, dark") {
    AppPickerView(model: .preview(phase: .accessMissing), actions: .preview)
        .preferredColorScheme(.dark)
}

#Preview("Nothing to tile") {
    AppPickerView(model: .preview(apps: []), actions: .preview)
}
