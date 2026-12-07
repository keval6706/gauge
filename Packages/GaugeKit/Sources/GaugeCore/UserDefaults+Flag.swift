import Foundation

extension UserDefaults {
    /// The Boolean stored under `key`, or `fallback` when nothing is stored.
    ///
    /// Reads through `bool(forKey:)`, so a launch argument such as `-key YES` (which
    /// arrives as the string "YES") counts as `true`, as do `1` and `true`.
    public func flag(forKey key: String, default fallback: Bool) -> Bool {
        object(forKey: key) == nil ? fallback : bool(forKey: key)
    }
}
