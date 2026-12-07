import SystemKit

/// Disk throughput over one interval, summed over every physical drive.
public struct DiskRates: Sendable, Equatable {
    /// Bytes read per second.
    public let readBytesPerSecond: Double
    /// Bytes written per second.
    public let writeBytesPerSecond: Double

    /// Creates a rate pair.
    public init(readBytesPerSecond: Double, writeBytesPerSecond: Double) {
        self.readBytesPerSecond = readBytesPerSecond
        self.writeBytesPerSecond = writeBytesPerSecond
    }
}

/// The read and write rates between two activity snapshots, or `nil` when no time passed
/// between them (or `to` is older than `from`).
///
/// Drives are matched by ID; one present in only one snapshot contributes nothing, and a
/// counter that went backwards (the drive was re-attached) counts as zero. Disk images are
/// skipped: their I/O is already counted on the drive that holds the image file.
func diskRates(from: DiskActivitySnapshot, to later: DiskActivitySnapshot) -> DiskRates? {
    let elapsed = later.timestamp - from.timestamp
    guard elapsed > .zero else { return nil }
    let seconds = elapsed / .seconds(1)
    let previous = Dictionary(from.drives.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    var read: UInt64 = 0
    var written: UInt64 = 0
    for current in later.drives where current.location != .file {
        guard let old = previous[current.id] else { continue }
        read &+= delta(old.bytesRead, current.bytesRead)
        written &+= delta(old.bytesWritten, current.bytesWritten)
    }
    return DiskRates(readBytesPerSecond: Double(read) / seconds, writeBytesPerSecond: Double(written) / seconds)
}

/// `new - old`, or 0 when the counter went backwards.
private func delta(_ old: UInt64, _ new: UInt64) -> UInt64 {
    new >= old ? new - old : 0
}
