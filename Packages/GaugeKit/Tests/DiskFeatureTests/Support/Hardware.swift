import Foundation
import Testing

extension Tag {
    /// Tests that need real hardware (here: IOKit block storage drivers).
    @Tag static var hardware: Self
}

/// CI virtual machines may expose no physical block storage drivers; set
/// `GAUGE_SKIP_HARDWARE` to skip tests tagged `.hardware`. The mount table and volume
/// capacity work on VMs, so their tests are not tagged.
let skipHardware = ProcessInfo.processInfo.environment["GAUGE_SKIP_HARDWARE"] != nil
