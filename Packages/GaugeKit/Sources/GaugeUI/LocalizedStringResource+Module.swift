import Foundation

extension LocalizedStringResource.BundleDescription {
    /// GaugeUI's resource bundle, where its String Catalog lives.
    static var gaugeUI: Self { .atURL(Bundle.module.bundleURL) }
}
