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

/// One drive's throughput over one interval.
public struct DriveRates: Sendable, Equatable, Identifiable {
    /// The drive's registry entry ID (`BlockDriveCounters.id`).
    public let id: UInt64
    /// The BSD name of its whole disk, such as `"disk0"`, if known.
    public let bsdName: String?
    /// Its read and write rates.
    public let rates: DiskRates

    /// Creates a drive's rates.
    public init(id: UInt64, bsdName: String?, rates: DiskRates) {
        self.id = id
        self.bsdName = bsdName
        self.rates = rates
    }
}

/// The read and write rates of each drive present in both snapshots, by the rules of
/// ``diskRates(from:to:)``, in the later snapshot's order; empty when no time passed.
func driveRates(from: DiskActivitySnapshot, to later: DiskActivitySnapshot) -> [DriveRates] {
    let elapsed = later.timestamp - from.timestamp
    guard elapsed > .zero else { return [] }
    let seconds = elapsed / .seconds(1)
    let previous = Dictionary(from.drives.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    return later.drives.compactMap { current in
        guard current.location != .file, let old = previous[current.id] else { return nil }
        let rates = DiskRates(
            readBytesPerSecond: Double(delta(old.bytesRead, current.bytesRead)) / seconds,
            writeBytesPerSecond: Double(delta(old.bytesWritten, current.bytesWritten)) / seconds)
        return DriveRates(id: current.id, bsdName: current.bsdName, rates: rates)
    }
}
