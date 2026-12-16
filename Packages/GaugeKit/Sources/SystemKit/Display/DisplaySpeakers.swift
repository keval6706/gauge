import Foundation
import IOKit

/// The volume of an external display's own speakers, over DDC/CI, for displays whose speakers
/// macOS can't set the volume of (many HDMI and DisplayPort monitors).
///
/// It works on Apple silicon, through IOKit's `IOAVService` calls. They are private, so they
/// are looked up while Gauge runs (see docs/PRIVATE_APIS.md); without them, or on an Intel Mac,
/// ``speakers(named:)`` finds nothing. The level is VCP code 0x62, "Audio speaker volume",
/// 0 to 100.
public final class DisplaySpeakers: @unchecked Sendable {
    /// The display's product name.
    public let name: String
    private let service: CFTypeRef
    private let lock = NSLock()

    private init(name: String, service: CFTypeRef) {
        self.name = name
        self.service = service
    }

    /// The speakers of the external display called `name` (an output's name usually is the
    /// display's), or, if only one external display is connected, that one's.
    public static func speakers(named name: String) -> DisplaySpeakers? {
        guard let calls = IOAVCalls.shared else { return nil }
        let displays = externalDisplays(calls)
        let lowered = name.lowercased()
        let match =
            displays.first { $0.name.lowercased() == lowered }
            ?? displays.first { lowered.contains($0.name.lowercased()) || $0.name.lowercased().contains(lowered) }
            ?? (displays.count == 1 ? displays.first : nil)
        return match.map { DisplaySpeakers(name: $0.name, service: $0.service) }
    }

    /// The speakers' volume, 0...1, or nil if the display doesn't answer.
    public func volume() -> Float? {
        guard let calls = IOAVCalls.shared else { return nil }
        lock.lock()
        defer { lock.unlock() }
        var request: [UInt8] = [0x82, 0x01, Self.volumeCode]
        request.append(Self.checksum(request, seed: 0x6E ^ 0x51))
        guard calls.write(service, 0x37, 0x51, &request, UInt32(request.count)) == 0 else { return nil }
        usleep(40_000)
        var reply = [UInt8](repeating: 0, count: 12)
        guard calls.read(service, 0x37, 0x51, &reply, UInt32(reply.count)) == 0 else { return nil }
        return Self.parseVolume(reply)
    }

    /// Sets the speakers' volume, 0...1; false if the display didn't take it.
    @discardableResult
    public func setVolume(_ volume: Float) -> Bool {
        guard let calls = IOAVCalls.shared else { return false }
        let value = UInt16((min(max(volume, 0), 1) * 100).rounded())
        lock.lock()
        defer { lock.unlock() }
        var data: [UInt8] = [0x84, 0x03, Self.volumeCode, UInt8(value >> 8), UInt8(value & 0xFF)]
        data.append(Self.checksum(data, seed: 0x6E ^ 0x51))
        return calls.write(service, 0x37, 0x51, &data, UInt32(data.count)) == 0
    }

    /// VCP code 0x62: audio speaker volume.
    static let volumeCode: UInt8 = 0x62

    /// The DDC checksum: every byte XORed with `seed` (the addresses).
    static func checksum(_ bytes: [UInt8], seed: UInt8) -> UInt8 {
        bytes.reduce(seed, ^)
    }

    /// The volume in a "VCP feature reply" for code 0x62, or nil if it isn't one.
    static func parseVolume(_ reply: [UInt8]) -> Float? {
        guard reply.count >= 10, reply[2] == 0x02, reply[3] == 0x00, reply[4] == volumeCode else { return nil }
        let maximum = Int(reply[6]) << 8 | Int(reply[7])
        let current = Int(reply[8]) << 8 | Int(reply[9])
        guard maximum > 0 else { return nil }
        return Float(min(current, maximum)) / Float(maximum)
    }

    // MARK: - Finding displays

    private struct Display {
        let name: String
        let service: CFTypeRef
    }

    /// External displays' AV services, each named by the display it shares a parent with.
    private static func externalDisplays(_ calls: IOAVCalls) -> [Display] {
        let names = productNames()
        return services(named: "DCPAVServiceProxy").compactMap { entry, path in
            defer { IOObjectRelease(entry) }
            guard property(entry, "Location") as? String == "External",
                let service = calls.create(kCFAllocatorDefault, entry)?.takeRetainedValue()
            else { return nil }
            let name = names.max { commonPrefix($0.path, path) < commonPrefix($1.path, path) }?.name
            return Display(name: name ?? "Display", service: service)
        }
    }

    /// Display product names from the framebuffers' attributes, with their registry paths.
    private static func productNames() -> [(name: String, path: String)] {
        services(named: "AppleCLCD2").compactMap { entry, path in
            defer { IOObjectRelease(entry) }
            guard let attributes = property(entry, "DisplayAttributes") as? [String: Any],
                let product = attributes["ProductAttributes"] as? [String: Any],
                let name = product["ProductName"] as? String
            else { return nil }
            return (name, path)
        }
    }

    private static func services(named name: String) -> [(io_registry_entry_t, String)] {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceNameMatching(name), &iterator) == KERN_SUCCESS
        else { return [] }
        defer { IOObjectRelease(iterator) }
        var found: [(io_registry_entry_t, String)] = []
        while case let entry = IOIteratorNext(iterator), entry != 0 {
            var path = [CChar](repeating: 0, count: 1024)
            let status = IORegistryEntryGetPath(entry, kIOServicePlane, &path)
            let bytes = path.prefix { $0 != 0 }.map(UInt8.init)
            let text = status == KERN_SUCCESS ? String(bytes: bytes, encoding: .utf8) ?? "" : ""
            found.append((entry, text))
        }
        return found
    }

    private static func property(_ entry: io_registry_entry_t, _ key: String) -> Any? {
        IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    }

    private static func commonPrefix(_ lhs: String, _ rhs: String) -> Int {
        zip(lhs, rhs).prefix { $0 == $1 }.count
    }
}

/// IOKit's private `IOAVService` calls, looked up at run time.
private struct IOAVCalls: @unchecked Sendable {
    typealias Create = @convention(c) (CFAllocator?, io_service_t) -> Unmanaged<CFTypeRef>?
    typealias Transfer = @convention(c) (CFTypeRef, UInt32, UInt32, UnsafeMutableRawPointer, UInt32) -> Int32

    let create: Create
    let write: Transfer
    let read: Transfer

    static let shared: IOAVCalls? = {
        let handle = UnsafeMutableRawPointer(bitPattern: -2)
        guard let create = dlsym(handle, "IOAVServiceCreateWithService"),
            let write = dlsym(handle, "IOAVServiceWriteI2C"), let read = dlsym(handle, "IOAVServiceReadI2C")
        else { return nil }
        return IOAVCalls(
            create: unsafeBitCast(create, to: Create.self), write: unsafeBitCast(write, to: Transfer.self),
            read: unsafeBitCast(read, to: Transfer.self))
    }()
}
