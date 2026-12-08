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

    /// Runs `executable` and returns what it prints. Gives up after `timeout`: the process is
    /// asked to stop, killed a second later if it hasn't, and not waited for.
    static func run(executable: String, arguments: [String], timeout: Duration) async throws -> Data {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let output = Pipe()
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice

        return try await withCheckedThrowingContinuation { continuation in
            let result = ResumeOnce(continuation)
            do {
                try process.run()
            } catch {
                result.resume(throwing: SystemKitError.commandFailed(executable))
                return
            }
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout.timeInterval) {
                guard process.isRunning else { return }
                result.resume(throwing: SystemKitError.commandFailed(executable))
                process.terminate()
                DispatchQueue.global().asyncAfter(deadline: .now() + 1) {
                    if process.isRunning { kill(process.processIdentifier, SIGKILL) }
                }
            }
            // Read while it runs: output larger than the pipe's buffer would otherwise
            // block the process before it exits. The read ends when the process does.
            DispatchQueue.global().async {
                let data = output.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                guard process.terminationStatus == 0 else {
                    result.resume(throwing: SystemKitError.commandFailed(executable))
                    return
                }
                result.resume(returning: data)
            }
        }
    }
}

/// Resumes a continuation once: the first of the timeout and the process's end wins.
private final class ResumeOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Data, any Error>?

    init(_ continuation: CheckedContinuation<Data, any Error>) {
        self.continuation = continuation
    }

    func resume(returning data: Data) {
        take()?.resume(returning: data)
    }

    func resume(throwing error: any Error) {
        take()?.resume(throwing: error)
    }

    private func take() -> CheckedContinuation<Data, any Error>? {
        lock.withLock {
            defer { continuation = nil }
            return continuation
        }
    }
}

extension Duration {
    /// The duration in seconds, for Dispatch.
    fileprivate var timeInterval: TimeInterval {
        let (seconds, attoseconds) = components
        return TimeInterval(seconds) + TimeInterval(attoseconds) / 1e18
    }
}
