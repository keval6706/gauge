import Foundation
import Testing

extension Tag {
    /// Tests that need real Apple Silicon hardware (SMC, HID sensors).
    @Tag static var hardware: Self
}

/// CI virtual machines have no SMC or HID sensors; set `GAUGE_SKIP_HARDWARE` to skip
/// tests tagged `.hardware`. Mach and libproc calls work on VMs, so their tests are
/// not tagged. Copy this file into any new test target that reads hardware.
let skipHardware = ProcessInfo.processInfo.environment["GAUGE_SKIP_HARDWARE"] != nil
