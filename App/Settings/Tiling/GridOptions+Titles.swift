import RutaCore

extension UnevenStrategy {
    /// The name shown in the strategy picker.
    var title: String {
        switch self {
        case .focusedLarger: "Focused window larger"
        case .stretchLastRow: "Stretch last row"
        case .uniform: "Even cells"
        }
    }

    /// One sentence on what the strategy does with leftover cells.
    var summary: String {
        switch self {
        case .focusedLarger: "The window you're working in takes the leftover cells."
        case .stretchLastRow: "Windows in the last row grow to fill it."
        case .uniform: "Every window gets the same size; leftover cells stay empty."
        }
    }
}

extension WindowOrderingPolicy {
    /// The name shown in the ordering picker.
    var title: String {
        switch self {
        case .focusedFirstThenApp: "Focused first, grouped by app"
        case .readingOrder: "Keep current positions"
        }
    }
}
