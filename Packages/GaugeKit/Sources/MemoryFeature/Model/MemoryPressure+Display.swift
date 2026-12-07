import GaugeUI
import SwiftUI

extension MemoryPressure {
    /// The level's name, for example "Normal".
    var title: LocalizedStringResource {
        switch self {
        case .normal: LocalizedStringResource("Normal", bundle: .memoryFeature)
        case .warning: LocalizedStringResource("Warning", bundle: .memoryFeature)
        case .critical: LocalizedStringResource("Critical", bundle: .memoryFeature)
        }
    }

    /// The colour the pressure graph and legend take at this level.
    var color: Color {
        switch self {
        case .normal: GaugeColor.memoryPressure
        case .warning: .yellow
        case .critical: .red
        }
    }
}
