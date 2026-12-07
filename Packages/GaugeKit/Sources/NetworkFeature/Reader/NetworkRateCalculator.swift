import SystemKit

/// One interface's rates over a sampling interval, in bytes per second.
public struct InterfaceRate: Sendable, Equatable {
    /// The BSD name, for example "en0".
    public let name: String
    /// Bytes received per second.
    public let download: Double
    /// Bytes sent per second.
    public let upload: Double

    /// Creates a rate.
    public init(name: String, download: Double, upload: Double) {
        self.name = name
        self.download = download
        self.upload = upload
    }
}

/// Network traffic over one sampling interval, across the counted (Wi-Fi and Ethernet) interfaces.
public struct NetworkUsage: Sendable, Equatable {
    /// Per-interface rates, in the order the kernel lists the interfaces.
    public let interfaces: [InterfaceRate]
    /// Total bytes received per second.
    public let download: Double
    /// Total bytes sent per second.
    public let upload: Double
    /// Bytes received during the interval.
    public let receivedBytes: UInt64
    /// Bytes sent during the interval.
    public let sentBytes: UInt64

    /// Creates a usage figure.
    public init(
        interfaces: [InterfaceRate], download: Double, upload: Double, receivedBytes: UInt64, sentBytes: UInt64
    ) {
        self.interfaces = interfaces
        self.download = download
        self.upload = upload
        self.receivedBytes = receivedBytes
        self.sentBytes = sentBytes
    }
}

/// The bytes a 32-bit interface counter advanced from `old` to `new`.
///
/// The counters wrap at 2^32, so a smaller `new` normally means a wrap. When the link
/// changed in between (the adapter reattached) and `new` is smaller, the counter restarted
/// at zero instead, so all of `new` is new traffic.
func counterDelta(old: UInt32, new: UInt32, linkChanged: Bool) -> UInt64 {
    if linkChanged && new < old { return UInt64(new) }
    return UInt64(new &- old)
}

/// Whether traffic on `name` counts towards the totals: only hardware Wi-Fi and Ethernet
/// ports do, so VPN tunnels, loopback, bridges and AWDL are never counted twice.
func isCounted(_ name: String, ports: [HardwarePort]) -> Bool {
    ports.contains { $0.bsdName == name && ($0.kind == .wifi || $0.kind == .ethernet) }
}

/// The traffic between two snapshots, or `nil` when `new` isn't later than `old`.
///
/// An interface counts only when it is in both snapshots, so one that just appeared waits
/// for a baseline and one that vanished is dropped.
func networkUsage(from old: NetworkSnapshot, to new: NetworkSnapshot) -> NetworkUsage? {
    let seconds = (new.timestamp - old.timestamp) / .seconds(1)
    guard seconds > 0 else { return nil }
    let previous = Dictionary(old.interfaces.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
    var rates: [InterfaceRate] = []
    var received: UInt64 = 0
    var sent: UInt64 = 0
    for current in new.interfaces where isCounted(current.name, ports: new.ports) {
        guard let before = previous[current.name] else { continue }
        let linkChanged = before.lastChange != current.lastChange
        let inBytes = counterDelta(old: before.bytesIn, new: current.bytesIn, linkChanged: linkChanged)
        let outBytes = counterDelta(old: before.bytesOut, new: current.bytesOut, linkChanged: linkChanged)
        received += inBytes
        sent += outBytes
        rates.append(
            InterfaceRate(name: current.name, download: Double(inBytes) / seconds, upload: Double(outBytes) / seconds))
    }
    return NetworkUsage(
        interfaces: rates, download: Double(received) / seconds, upload: Double(sent) / seconds,
        receivedBytes: received, sentBytes: sent)
}
