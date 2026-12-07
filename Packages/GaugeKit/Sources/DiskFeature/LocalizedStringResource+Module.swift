import Foundation

extension LocalizedStringResource.BundleDescription {
    /// This module's resource bundle, where its String Catalog lives.
    static var diskFeature: Self { .atURL(Bundle.module.bundleURL) }
}
