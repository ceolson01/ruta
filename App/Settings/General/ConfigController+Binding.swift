import RutaCore
import RutaFeatures
import SwiftUI

extension ConfigController {
    /// A two-way binding to one value in the config.
    ///
    /// Reading goes through the observable ``config``, so a view re-renders
    /// when the file is edited by hand. Writing goes through ``update(_:)``,
    /// so every change is validated and saved immediately.
    func binding<Value>(_ keyPath: WritableKeyPath<RutaConfig, Value>) -> Binding<Value> {
        Binding(
            get: { self.config[keyPath: keyPath] },
            set: { newValue in self.update { $0[keyPath: keyPath] = newValue } })
    }
}
