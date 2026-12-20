import RutaFeatures
import SwiftUI

/// The bottom of the picker: the Tile button and "Save as Group…", or,
/// while a group is being named, the name field and its buttons.
///
/// The Tile button's title says what Return would do right now: tile the
/// checked apps, or the highlighted one when none is checked.
struct AppPickerFooter: View {
    @Bindable var model: AppPickerModel
    let actions: AppPickerActions
    /// Lets the group name field take keyboard focus.
    let focusedField: FocusState<AppPickerField?>.Binding

    var body: some View {
        Group {
            if model.isNamingGroup {
                naming
            } else {
                choosing
            }
        }
        .padding(Theme.Spacing.sm)
    }

    // MARK: Choosing apps

    private var choosing: some View {
        HStack(spacing: Theme.Spacing.xs) {
            if let savedGroupName = model.savedGroupName {
                Label("Saved “\(savedGroupName)”", systemImage: "checkmark.circle.fill")
                    .font(Theme.Typography.caption)
                    .foregroundStyle(Theme.secondaryAccent)
                    .lineLimit(1)
            } else {
                Button("Save as Group…", action: model.beginNamingGroup)
                    .keyboardShortcut("s")
                    .disabled(model.checkedApps.isEmpty)
                    .help("Save the checked apps as a group to tile again later (⌘S)")
            }
            Spacer()
            Button(action: actions.tile) {
                tileTitle
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.accentFill)
            .disabled(model.appsToTile.isEmpty)
        }
    }

    private var tileTitle: Text {
        let checkedCount = model.checkedApps.count
        if checkedCount > 0 {
            return Text("Tile ^[\(checkedCount) App](inflect: true)")
        }
        if let app = model.highlightedApp {
            return Text("Tile \(app.name)")
        }
        return Text("Tile")
    }

    // MARK: Naming a group

    private var naming: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            Text("New group of \(model.checkedApps.map(\.name).formatted(.list(type: .and)))")
                .font(Theme.Typography.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            HStack(spacing: Theme.Spacing.xs) {
                TextField("Group Name", text: $model.groupName, prompt: Text("Group name"))
                    .textFieldStyle(.roundedBorder)
                    .focused(focusedField, equals: .groupName)
                Button("Cancel", action: model.cancelNamingGroup)
                Button("Save Group", action: actions.saveGroup)
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.accentFill)
                    .disabled(!model.canSaveGroup)
            }
        }
    }
}

#Preview("Footer", traits: .sizeThatFitsLayout) {
    @Previewable @FocusState var focusedField: AppPickerField?
    VStack(spacing: 0) {
        AppPickerFooter(
            model: .preview(checked: ["com.apple.Terminal", "com.apple.Safari"]), actions: .preview,
            focusedField: $focusedField)
        Divider()
        AppPickerFooter(model: .preview(), actions: .preview, focusedField: $focusedField)
        Divider()
        AppPickerFooter(
            model: .preview(checked: ["com.apple.Terminal", "com.apple.Safari"], groupName: "Coding"),
            actions: .preview, focusedField: $focusedField)
    }
    .frame(width: AppPickerView.size.width)
}
