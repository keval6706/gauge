import Foundation

/// The Bluetooth section of System Information, as JSON: every paired device, whether it
/// is connected, its kind, and for AirPods and similar, the battery of each part. It is
/// what `system_profiler SPBluetoothDataType -json` prints, and needs no permission.
public enum BluetoothReport {
    static let executable = "/usr/sbin/system_profiler"
    static let arguments = ["SPBluetoothDataType", "-json"]

    /// Runs the report, off the caller's actor.
    /// - Throws: ``SystemKitError/commandFailed(_:)`` if it fails or runs past `timeout`.
    public static func read(timeout: Duration = .seconds(5)) async throws -> Data {
        try await run(executable: executable, arguments: arguments, timeout: timeout)
    }

    /// Runs `executable` and returns what it prints. Stops it after `timeout`.
    static func run(executable: String, arguments: [String], timeout: Duration) async throws -> Data {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        let timedOut = TimeoutFlag()

        let data: Data = try await withCheckedThrowingContinuation { continuation in
            do {
                try process.run()
            } catch {
                continuation.resume(throwing: SystemKitError.commandFailed(executable))
                return
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout.timeInterval) {
                guard process.isRunning else { return }
                timedOut.set()
                process.terminate()
            }
            // Read while it runs: output larger than the pipe's buffer would otherwise
            // block the process before it exits. The read ends when the process does.
            DispatchQueue.global().async {
                let data = output.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                continuation.resume(returning: data)
            }
        }
        guard !timedOut.isSet, process.terminationStatus == 0 else {
            throw SystemKitError.commandFailed(executable)
        }
        return data
    }
}

/// Set once from the timeout timer, read after the process has ended.
private final class TimeoutFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false

    var isSet: Bool { lock.withLock { value } }

    func set() { lock.withLock { value = true } }
}

extension Duration {
    /// The duration in seconds, for Dispatch.
    fileprivate var timeInterval: TimeInterval {
        let (seconds, attoseconds) = components
        return TimeInterval(seconds) + TimeInterval(attoseconds) / 1e18
    }
}
