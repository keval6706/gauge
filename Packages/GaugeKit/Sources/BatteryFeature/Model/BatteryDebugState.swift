#if DEBUG
    import Foundation

    /// A debug-only override of the menu bar battery state, for checking the glyphs on a Mac
    /// that can't be unplugged. Pass it as a launch argument, which lands in the argument
    /// domain and is never saved:
    ///
    ///     Gauge.app/Contents/MacOS/Gauge -battery.debugState charging
    ///
    /// `charging` draws the bolt, `plugged` the plug, `battery` neither; the real charge level
    /// is kept. Compiled only in DEBUG builds.
    enum BatteryDebugState: String {
        case charging
        case plugged
        case battery

        /// The launch argument's key.
        static let defaultsKey = "battery.debugState"

        /// The override passed at launch, if any.
        static var current: Self? {
            UserDefaults.standard.string(forKey: defaultsKey).flatMap(Self.init(rawValue:))
        }

        /// The power state this override stands for.
        var power: (isOnACPower: Bool, isCharging: Bool) {
            switch self {
            case .charging: (true, true)
            case .plugged: (true, false)
            case .battery: (false, false)
            }
        }
    }
#endif
