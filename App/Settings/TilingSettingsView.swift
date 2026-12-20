import Foundation
import RutaCore
import RutaFeatures
import SwiftUI

/// The Tiling tab: how the smart grid picks its shape and fills it, with a
/// live preview of the result.
struct TilingSettingsView: View {
    @Environment(ConfigController.self) private var configController

    var body: some View {
        let config = configController.config
        Form {
            Section {
                Picker("Leftover cells", selection: configController.binding(\.grid.unevenStrategy)) {
                    ForEach(UnevenStrategy.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Text(config.grid.unevenStrategy.summary)
                    .font(Theme.Typography.caption)
                    .foregroundStyle(.secondary)
                Picker("Window order", selection: configController.binding(\.grid.ordering)) {
                    ForEach(WindowOrderingPolicy.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            } header: {
                Text("Layout")
            }

            Section {
                Stepper(
                    "Most columns: \(config.grid.maxColumns)",
                    value: configController.binding(\.grid.maxColumns), in: RutaConfig.Limits.columns)
                Stepper(
                    "Most rows: \(config.grid.maxRows)",
                    value: configController.binding(\.grid.maxRows), in: RutaConfig.Limits.rows)
                LabeledContent("Preferred cell shape") {
                    HStack {
                        Text("Taller").font(Theme.Typography.caption).foregroundStyle(.secondary)
                        Slider(value: cellShape, in: Self.cellShapeRange)
                            .frame(width: 140)
                        Text("Wider").font(Theme.Typography.caption).foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("Grid Size")
            } footer: {
                // The steppers keep their landscape names; GridLimits swaps
                // them for a portrait display, so say so where they're set.
                Text("On a portrait display, the column and row limits swap.")
            }

            Section {
                Toggle("Cycle shapes when pressed again", isOn: configController.binding(\.grid.cycleOnRepeat))
            } footer: {
                Text("Pressing a tile shortcut again switches to the next-best grid.")
            }

            Section {
                TilingPreview(options: config.grid, gaps: config.gaps)
                    .padding(.vertical, Theme.Spacing.xs)
            } header: {
                Text("Preview")
            } footer: {
                Text("The tinted window is the focused one. A 16:10 display is shown.")
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }

    /// The slider's range: the cell aspect on a base-2 logarithmic scale, so
    /// "twice as wide" and "twice as tall" sit the same distance from square.
    private static let cellShapeRange =
        log2(RutaConfig.Limits.cellAspect.lowerBound)...log2(RutaConfig.Limits.cellAspect.upperBound)

    /// The preferred cell aspect as a position on ``cellShapeRange``. Written
    /// values are rounded to two decimals so the file stays readable.
    private var cellShape: Binding<Double> {
        Binding(
            get: { log2(configController.config.grid.preferredCellAspect) },
            set: { position in
                let aspect = (pow(2, position) * 100).rounded() / 100
                configController.update { $0.grid.preferredCellAspect = aspect }
            })
    }
}

#Preview("Tiling") {
    TilingSettingsView()
        .previewEnvironment()
        .frame(width: Theme.settingsWidth, height: 460)
        .background(Theme.background)
}

#Preview("Tiling, even cells") {
    TilingSettingsView()
        .previewEnvironment(config: RutaConfig(grid: GridOptions(unevenStrategy: .uniform, ordering: .readingOrder)))
        .frame(width: Theme.settingsWidth, height: 460)
        .background(Theme.background)
}
