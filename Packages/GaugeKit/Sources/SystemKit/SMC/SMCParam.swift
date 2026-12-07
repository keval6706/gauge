// Swift mirror of the AppleSMC user-client parameter block (`smc_param_t` in the
// smcdump prototype). Hand-written because no maintained library exposes it.
// Nested C structs are flattened with explicit padding so the layout is exactly the
// 80-byte C layout (Swift would otherwise pack nested structs by size, not stride).

// swiftlint:disable large_tuple
/// Fixed 32-byte payload buffer of an SMC call.
typealias SMCBytes = (
    UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
    UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
    UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
    UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8
)
// swiftlint:enable large_tuple

/// The struct passed in and out of `IOConnectCallStructMethod` for AppleSMC.
struct SMCParam {
    // Offsets of the C layout are noted per field; verified by SMCParamLayoutTests.
    var key: UInt32 = 0  // 0
    var versMajor: UInt8 = 0  // 4
    var versMinor: UInt8 = 0
    var versBuild: UInt8 = 0
    var versReserved: UInt8 = 0
    var versRelease: UInt16 = 0  // 8
    var padVers: UInt16 = 0  // 10 (C pads plimit to 4-byte alignment)
    var plimitVersion: UInt16 = 0  // 12
    var plimitLength: UInt16 = 0
    var plimitCPU: UInt32 = 0  // 16
    var plimitGPU: UInt32 = 0
    var plimitMemory: UInt32 = 0
    var keyInfoDataSize: UInt32 = 0  // 28
    var keyInfoDataType: UInt32 = 0  // 32
    var keyInfoDataAttributes: UInt8 = 0  // 36
    var padKeyInfo0: UInt8 = 0  // 37 (C pads key_info to 12 bytes)
    var padKeyInfo1: UInt16 = 0  // 38
    var result: UInt8 = 0  // 40
    var status: UInt8 = 0
    var data8: UInt8 = 0  // 42
    var padData8: UInt8 = 0  // 43
    var data32: UInt32 = 0  // 44
    var bytes: SMCBytes = (
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    )  // 48..80

    /// Maximum payload size of one SMC value.
    static let maxBytes = 32
}
