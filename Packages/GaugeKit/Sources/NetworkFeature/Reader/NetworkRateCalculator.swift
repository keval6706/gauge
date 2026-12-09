import SystemKit

/// One interface's rates over a sampling interval, in bytes per second.
public struct InterfaceRate: Sendable, Equatable {
    /// The BSD name, for example "en0".
    public let name: String
    /// Bytes received per second.
    public let download: Double
    /// Bytes sent per second.
    public let upload: Double
    /// Bytes received during the interval.
    public let receivedBytes: UInt64
    /// Bytes sent during the interval.
    public let sentBytes: UInt64

    /// Creates a rate.
    public init(name: String, download: Double, upload: Double, receivedBytes: UInt64 = 0, sentBytes: UInt64 = 0) {
        self.name = name
        self.download = download
        self.upload = upload
        self.receivedBytes = receivedBytes
        self.sentBytes = sentBytes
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

/// Bits per byte, for comparing byte counts with link speeds.
let bitsPerByte = 8.0
/// The lowest link speed a wrap is judged against, 10 Gb/s: the 32-bit baud field
/// under-reports fast links, so slower reported speeds are lifted to this.
let minimumWrapCeilingBitsPerSecond = 10_000_000_000.0
/// Headroom over the link speed before an implied rate is called impossible.
let wrapCeilingHeadroom = 1.25
/// The ceiling when the interface reports no link speed, 25 Gb/s.
let unknownLinkWrapCeilingBitsPerSecond = 25_000_000_000.0

/// The fastest rate believed, 100 Gb/s in bytes per second; anything faster is a reset.
let fastestPlausibleRate: Double = 12_500_000_000

/// The fastest rate, in bits per second, a counter wrap on a link of `baudRate` can imply:
/// the link speed (at least 10 Gb/s) plus 25%, or 25 Gb/s when the speed is unknown.
func wrapCeiling(baudRate: UInt64?) -> Double {
    guard let baudRate else { return unknownLinkWrapCeilingBitsPerSecond }
    return max(Double(baudRate), minimumWrapCeilingBitsPerSecond) * wrapCeilingHeadroom
}

/// The bytes a 32-bit interface counter advanced from `old` to `new` over `seconds`.
///
/// The counters wrap at 2^32, so a smaller `new` normally means a wrap. When the link
/// changed in between (the adapter reattached) and `new` is smaller, the counter restarted
/// at zero instead, so all of `new` is new traffic. A smaller `new` with no link change is
/// judged by the rate the wrap implies: at or below `ceiling` (bits per second, see
/// ``wrapCeiling(baudRate:)``) it is a wrap; faster, it is a restart the link time missed,
/// and counts 0 rather than up to 4 GB.
func counterDelta(
    old: UInt32, new: UInt32, linkChanged: Bool, seconds: Double = 1,
    ceiling: Double = unknownLinkWrapCeilingBitsPerSecond
) -> UInt64 {
    guard new < old else { return UInt64(new - old) }
    if linkChanged { return UInt64(new) }
    let wrapped = UInt64(new &- old)
    return Double(wrapped) * bitsPerByte / seconds <= ceiling ? wrapped : 0
}

/// `bytes` over `seconds`, or 0 when that is faster than ``fastestPlausibleRate``, which
/// only a counter reset can produce.
func plausibleDelta(_ bytes: UInt64, over seconds: Double) -> UInt64 {
    Double(bytes) / seconds > fastestPlausibleRate ? 0 : bytes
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
        let ceiling = wrapCeiling(baudRate: current.baudRate ?? before.baudRate)
        let inBytes = plausibleDelta(
            counterDelta(
                old: before.bytesIn, new: current.bytesIn, linkChanged: linkChanged, seconds: seconds,
                ceiling: ceiling), over: seconds)
        let outBytes = plausibleDelta(
            counterDelta(
                old: before.bytesOut, new: current.bytesOut, linkChanged: linkChanged, seconds: seconds,
                ceiling: ceiling), over: seconds)
        received += inBytes
        sent += outBytes
        rates.append(
            InterfaceRate(
                name: current.name, download: Double(inBytes) / seconds, upload: Double(outBytes) / seconds,
                receivedBytes: inBytes, sentBytes: outBytes))
    }
    return NetworkUsage(
        interfaces: rates, download: Double(received) / seconds, upload: Double(sent) / seconds,
        receivedBytes: received, sentBytes: sent)
}

/// `usage` counting only `interface`: its rates and bytes in place of the totals. Unchanged
/// when `interface` is `nil` (add up every adapter) or isn't a counted adapter, such as a
/// VPN tunnel, so the rates never go blank.
func scopedUsage(_ usage: NetworkUsage, to interface: String?) -> NetworkUsage {
    guard let interface, let rate = usage.interfaces.first(where: { $0.name == interface }) else { return usage }
    return NetworkUsage(
        interfaces: usage.interfaces, download: rate.download, upload: rate.upload, receivedBytes: rate.receivedBytes,
        sentBytes: rate.sentBytes)
}
