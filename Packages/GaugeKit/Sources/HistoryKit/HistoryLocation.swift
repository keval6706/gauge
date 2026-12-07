import Foundation

/// Where the history database lives.
public enum HistoryLocation {
    /// `<applicationSupport>/<bundleID ?? "Gauge">`
    public static func directory(applicationSupport: URL, bundleID: String?) -> URL {
        applicationSupport.appendingPathComponent(bundleID ?? "Gauge", isDirectory: true)
    }
}
