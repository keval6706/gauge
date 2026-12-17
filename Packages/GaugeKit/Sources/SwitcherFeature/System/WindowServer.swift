import ApplicationServices
import CoreGraphics
import Darwin

/// The private window server calls the switcher needs, looked up with `dlsym` at first use so
/// a macOS without one only loses what it does (see docs/PRIVATE_APIS.md).
enum WindowServer {
    typealias ConnectionID = Int32

    /// SetFrontProcess option: the request comes from the user.
    static let userGeneratedFront: UInt32 = 0x200

    // MARK: - Lookup

    private nonisolated(unsafe) static let skyLight: UnsafeMutableRawPointer? = dlopen(
        "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)

    /// The address of `name` in SkyLight, else anywhere already loaded.
    private static func symbol(_ name: String) -> UnsafeMutableRawPointer? {
        if let skyLight, let found = dlsym(skyLight, name) { return found }
        return dlsym(UnsafeMutableRawPointer(bitPattern: -2), name)
    }

    private static func function<T>(_ name: String, as type: T.Type) -> T? {
        symbol(name).map { unsafeBitCast($0, to: type) }
    }

    private typealias MainConnection = @convention(c) () -> ConnectionID
    private typealias CopySpacesForWindows =
        @convention(c) (ConnectionID, Int32, CFArray) -> Unmanaged<CFArray>?
    private typealias CopyManagedDisplaySpaces = @convention(c) (ConnectionID) -> Unmanaged<CFArray>?
    private typealias ElementWindow = @convention(c) (AXUIElement, UnsafeMutablePointer<CGWindowID>) -> AXError
    private typealias ProcessForPID = @convention(c) (pid_t, UnsafeMutablePointer<ProcessSerialNumber>) -> OSStatus
    private typealias SetFrontProcess =
        @convention(c) (UnsafeMutablePointer<ProcessSerialNumber>, CGWindowID, UInt32) -> CGError
    private typealias PostEventRecord =
        @convention(c) (UnsafeMutablePointer<ProcessSerialNumber>, UnsafeMutablePointer<UInt8>) -> CGError
    private typealias SetHotKeyEnabled = @convention(c) (Int32, Bool) -> CGError
    private typealias IsHotKeyEnabled = @convention(c) (Int32) -> Bool
    private typealias GetHotKeyValue =
        @convention(c) (
            Int32, UnsafeMutablePointer<UInt16>?, UnsafeMutablePointer<UInt16>, UnsafeMutablePointer<UInt32>
        ) -> CGError
    private typealias CaptureWindowList =
        @convention(c) (ConnectionID, UnsafeMutablePointer<CGWindowID>, UInt32, UInt32) -> Unmanaged<CFArray>?

    private static let mainConnection = function(
        "CGSMainConnectionID", as: MainConnection.self)
    private static let copySpaces = function(
        "CGSCopySpacesForWindows", as: CopySpacesForWindows.self)
    private static let copyDisplaySpaces = function(
        "CGSCopyManagedDisplaySpaces", as: CopyManagedDisplaySpaces.self)
    private static let elementWindow = function(
        "_AXUIElementGetWindow", as: ElementWindow.self)
    private static let processForPID = function("GetProcessForPID", as: ProcessForPID.self)
    private static let setFrontProcess = function(
        "_SLPSSetFrontProcessWithOptions", as: SetFrontProcess.self)
    private static let postEventRecord = function(
        "SLPSPostEventRecordTo", as: PostEventRecord.self)
    private static let setHotKeyEnabled = function(
        "CGSSetSymbolicHotKeyEnabled", as: SetHotKeyEnabled.self)
    private static let isHotKeyEnabled = function(
        "CGSIsSymbolicHotKeyEnabled", as: IsHotKeyEnabled.self)
    private static let getHotKeyValue = function(
        "CGSGetSymbolicHotKeyValue", as: GetHotKeyValue.self)
    private static let captureWindowList = function(
        "CGSHWCaptureWindowList", as: CaptureWindowList.self)

    // MARK: - Windows and Spaces

    /// This process's connection to the window server, or nil when it can't be had.
    static var connection: ConnectionID? { mainConnection?() }

    /// The id of the window behind an Accessibility window element, or nil.
    static func windowID(of element: AXUIElement) -> CGWindowID? {
        var id: CGWindowID = 0
        guard let elementWindow, elementWindow(element, &id) == .success, id != 0 else { return nil }
        return id
    }

    /// The Spaces `window` is on: empty when it is on none (a leftover surface), nil when the
    /// window server can't be asked.
    static func spaces(of window: CGWindowID) -> [UInt64]? {
        guard let connection, let copySpaces else { return nil }
        let ids = [NSNumber(value: window)] as CFArray
        // Mask 0x7: current, other and fullscreen Spaces.
        guard let list = copySpaces(connection, 0x7, ids)?.takeRetainedValue() as? [NSNumber] else { return nil }
        return list.map(\.uint64Value)
    }

    /// Each display's Spaces as the window server describes them, or nil.
    static func managedDisplaySpaces() -> [[String: Any]]? {
        guard let connection, let copyDisplaySpaces else { return nil }
        return copyDisplaySpaces(connection)?.takeRetainedValue() as? [[String: Any]]
    }

    // MARK: - Bringing a window forward

    /// Makes `window` of `pid` the front window, as a click on it would, without bringing the
    /// app's other windows along. False when the calls are missing or refused.
    static func front(window: CGWindowID, of pid: pid_t, sendsClick: Bool) -> Bool {
        guard let processForPID, let setFrontProcess else { return false }
        var psn = ProcessSerialNumber()
        guard processForPID(pid, &psn) == noErr,
            setFrontProcess(&psn, window, userGeneratedFront) == .success
        else { return false }
        guard sendsClick else { return true }
        return makeKey(window: window, psn: &psn)
    }

    /// Sends the window a mouse-down far outside its content and resize edge, which makes it the
    /// key window. No mouse-up follows, so nothing in the window is pressed.
    private static func makeKey(window: CGWindowID, psn: inout ProcessSerialNumber) -> Bool {
        guard let postEventRecord else { return false }
        var record = [UInt8](repeating: 0, count: 0x100)
        record[0x04] = 0xF8
        record[0x08] = 0x01
        record[0x3A] = 0x10
        withUnsafeBytes(of: window.littleEndian) { record.replaceSubrange(0x3C..<0x40, with: $0) }
        let far = Float64(300_000)
        withUnsafeBytes(of: far.bitPattern.littleEndian) { record.replaceSubrange(0x20..<0x28, with: $0) }
        withUnsafeBytes(of: far.bitPattern.littleEndian) { record.replaceSubrange(0x28..<0x30, with: $0) }
        return record.withUnsafeMutableBufferPointer { buffer in
            guard let base = buffer.baseAddress else { return false }
            return postEventRecord(&psn, base) == .success
        }
    }

    // MARK: - Symbolic hotkeys

    /// Turns a macOS keyboard shortcut (by its symbolic hotkey number) on or off for this login
    /// session. False when the call is missing or refused.
    @discardableResult
    static func setSymbolicHotKey(_ hotKey: Int32, enabled: Bool) -> Bool {
        setHotKeyEnabled?(hotKey, enabled) == .success
    }

    /// Whether a macOS keyboard shortcut is on, or nil when it can't be read.
    static func isSymbolicHotKeyEnabled(_ hotKey: Int32) -> Bool? {
        isHotKeyEnabled?(hotKey)
    }

    /// The key code and Carbon-style modifier flags of a macOS keyboard shortcut, or nil.
    static func symbolicHotKey(_ hotKey: Int32) -> (keyCode: UInt16, modifiers: UInt32)? {
        guard let getHotKeyValue else { return nil }
        var keyCode: UInt16 = 0
        var modifiers: UInt32 = 0
        guard getHotKeyValue(hotKey, nil, &keyCode, &modifiers) == .success else { return nil }
        return (keyCode, modifiers)
    }

    // MARK: - Pictures

    /// A picture of `window`, also when it is minimized, covered or on another Space. Nil when
    /// the call is missing or gives nothing (no Screen Recording permission, for one).
    static func capture(window: CGWindowID) -> CGImage? {
        guard let connection, let captureWindowList else { return nil }
        var id = window
        // Best resolution (1 << 8) and ignoring the global clip (1 << 11).
        let options: UInt32 = (1 << 8) | (1 << 11)
        guard let images = captureWindowList(connection, &id, 1, options)?.takeRetainedValue() as? [CGImage],
            let image = images.first, image.width > 1, image.height > 1
        else { return nil }
        return image
    }
}
