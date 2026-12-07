import os

/// Shared unified-logging setup, so every module logs under one subsystem.
///
/// View logs with Console.app or `log stream --predicate 'subsystem == "io.github.OWNER.gauge"'`.
public enum Log {
    /// The unified-logging subsystem for all of Gauge (the app's bundle identifier).
    public static let subsystem = "io.github.OWNER.gauge"

    /// Returns a logger for one area of the app, such as a feature's id (`"cpu"`).
    public static func logger(category: String) -> Logger {
        Logger(subsystem: subsystem, category: category)
    }
}
