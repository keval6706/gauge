// Read-only client for the AppleSMC IOKit user client, ported from the smcdump
// prototype. Hand-written because no maintained Swift library exists for the
// (reverse-engineered) SMC protocol.

import Foundation
import IOKit

#if !arch(arm64)
    #error("Gauge supports Apple Silicon only")
#endif

/// An open connection to the System Management Controller.
///
/// All calls are serialized with an internal lock, so one instance may be shared
/// across threads.
public final class SMCConnection: Sendable {
    private enum Command: UInt8 {
        case readKey = 5
        case keyFromIndex = 8
        case keyInfo = 9
    }

    /// `kSMCHandleYPCEvent`, the struct-method selector of the AppleSMC user client.
    private static let userClientMethod: UInt32 = 2

    private let connection: io_connect_t
    private let lock = NSLock()

    /// Opens the IOKit service named `serviceName` (normally `AppleSMC`).
    /// - Throws: `SystemKitError.serviceNotFound` if no such service exists, or
    ///   `SystemKitError.kernel` if it cannot be opened.
    public init(serviceName: String = "AppleSMC") throws {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching(serviceName))
        guard service != IO_OBJECT_NULL else { throw SystemKitError.serviceNotFound(serviceName) }
        defer { IOObjectRelease(service) }
        var connection: io_connect_t = IO_OBJECT_NULL
        let result = IOServiceOpen(service, mach_task_self_, 0, &connection)
        guard result == KERN_SUCCESS else {
            throw SystemKitError.kernel(operation: "IOServiceOpen", code: result)
        }
        self.connection = connection
    }

    deinit { IOServiceClose(connection) }

    /// The number of keys the SMC exposes (the value of `#KEY`).
    public func keyCount() throws -> Int {
        let value = try read(SMCKey(rawValue: 0x234b_4559))  // "#KEY"
        guard value.bytes.count >= 4 else {
            throw SystemKitError.kernel(operation: "read #KEY", code: kIOReturnUnderrun)
        }
        return Int(value.bytes.prefix(4).reduce(UInt32(0)) { ($0 << 8) | UInt32($1) })
    }

    /// The key at position `index` in the SMC's key table.
    public func key(at index: Int) throws -> SMCKey {
        guard let index32 = UInt32(exactly: index) else {
            throw SystemKitError.kernel(operation: "key(at:)", code: kIOReturnBadArgument)
        }
        var input = SMCParam()
        input.data8 = Command.keyFromIndex.rawValue
        input.data32 = index32
        let output = try lock.withLock { try call(input, operation: "key(at:)") }
        guard output.result == 0 else {
            throw SystemKitError.kernel(operation: "key(at:)", code: Int32(output.result))
        }
        return SMCKey(rawValue: output.key)
    }

    /// Reads the current value of `key`.
    /// - Throws: `SystemKitError.keyNotFound` if the SMC rejects the key.
    public func read(_ key: SMCKey) throws -> SMCValue {
        try lock.withLock {
            var infoInput = SMCParam()
            infoInput.key = key.rawValue
            infoInput.data8 = Command.keyInfo.rawValue
            let info = try call(infoInput, operation: "read \(key)")
            guard info.result == 0 else { throw SystemKitError.keyNotFound(key.description) }

            var readInput = SMCParam()
            readInput.key = key.rawValue
            readInput.keyInfoDataSize = info.keyInfoDataSize
            readInput.data8 = Command.readKey.rawValue
            let output = try call(readInput, operation: "read \(key)")
            guard output.result == 0 else { throw SystemKitError.keyNotFound(key.description) }

            let size = min(Int(info.keyInfoDataSize), SMCParam.maxBytes)
            let bytes = withUnsafeBytes(of: output.bytes) { Array($0.prefix(size)) }
            return SMCValue(key: key, type: SMCKey(rawValue: info.keyInfoDataType), bytes: bytes)
        }
    }

    /// Every key in the SMC's key table, in table order.
    public func allKeys() throws -> [SMCKey] {
        try (0..<keyCount()).map { try key(at: $0) }
    }

    /// Performs one struct-method call. Caller must hold `lock`.
    private func call(_ input: SMCParam, operation: String) throws -> SMCParam {
        var input = input
        var output = SMCParam()
        var outputSize = MemoryLayout<SMCParam>.size
        let result = IOConnectCallStructMethod(
            connection, Self.userClientMethod, &input, MemoryLayout<SMCParam>.size,
            &output, &outputSize)
        guard result == KERN_SUCCESS else {
            throw SystemKitError.kernel(operation: operation, code: result)
        }
        return output
    }
}
