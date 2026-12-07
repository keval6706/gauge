import Testing

@testable import SystemKit

@Suite struct MountedFileSystemsTests {
    @Test func mountedFileSystemDecodesFlagsAndBytes() {
        let fs = MountedFileSystem(
            mountPoint: "/", device: "/dev/disk3s1s1", typeName: "apfs",
            flags: 0x1000 | 0x4000, blockSize: 4096, totalBlocks: 1000, availableBlocks: 250)
        #expect(fs.isLocal && fs.isRoot && fs.isBrowsable)
        #expect(fs.totalBytes == 4_096_000 && fs.availableBytes == 1_024_000)
        let hidden = MountedFileSystem(
            mountPoint: "/System/Volumes/VM", device: "/dev/disk3s6", typeName: "apfs",
            flags: 0x1000 | 0x100000, blockSize: 4096, totalBlocks: 1, availableBlocks: 1)
        #expect(!hidden.isBrowsable)
    }

    @Test func byteArithmeticSaturatesInsteadOfOverflowing() {
        let fs = MountedFileSystem(
            mountPoint: "/x", device: "", typeName: "smbfs", flags: 0, blockSize: .max, totalBlocks: .max,
            availableBlocks: .max)
        #expect(fs.totalBytes == .max && !fs.isLocal)
    }

    @Test func allIncludesTheRootFileSystem() throws {  // getfsstat works on CI VMs: untagged
        let root = try #require(try MountedFileSystems.all().first(where: \.isRoot))
        #expect(root.mountPoint == "/" && root.isLocal && root.totalBytes > 0)
    }
}
