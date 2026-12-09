import Testing

@testable import DiskFeature

@Suite struct DiskActivityCalculatorTests {
    @Test func ratesAreBytesPerSecondSummedOverDrives() {
        let r = diskRates(
            from: activity([drive(1, read: 0, written: 0), drive(2, read: 0, written: 0)], at: 0),
            to: activity(
                [drive(1, read: 4_000_000, written: 1_000_000), drive(2, read: 2_000_000, written: 0)], at: 2))
        #expect(r == DiskRates(readBytesPerSecond: 3_000_000, writeBytesPerSecond: 500_000))
    }

    @Test func diskImageDrivesAreExcludedFromRates() {
        let r = diskRates(
            from: activity([drive(3, read: 0, written: 0, location: .file)], at: 0),
            to: activity([drive(3, read: 9_000_000, written: 9_000_000, location: .file)], at: 1))
        #expect(r == DiskRates(readBytesPerSecond: 0, writeBytesPerSecond: 0))
    }

    @Test func driveThatAppearsOrDisappearsContributesNothing() {
        let r = diskRates(
            from: activity([drive(1, read: 0, written: 0)], at: 0),
            to: activity([drive(2, read: 5_000_000, written: 5_000_000)], at: 1))
        #expect(r == DiskRates(readBytesPerSecond: 0, writeBytesPerSecond: 0))
    }

    @Test func counterGoingBackwardsCountsAsZero() {
        let r = diskRates(
            from: activity([drive(1, read: 10_000, written: 0)], at: 0),
            to: activity([drive(1, read: 5_000, written: 0)], at: 1))
        #expect(r?.readBytesPerSecond == 0)
    }

    @Test func zeroOrNegativeElapsedTimeGivesNil() {
        let a = activity([drive(1, read: 0, written: 0)], at: 1)
        let b = activity([drive(1, read: 100, written: 100)], at: 1)
        #expect(diskRates(from: a, to: b) == nil)
        #expect(diskRates(from: b, to: activity([drive(1, read: 200, written: 200)], at: 0)) == nil)
    }
}

@Suite struct DriveRatesTests {
    @Test func ratesPerDriveSkipDiskImagesAndNewDrives() {
        let rates = driveRates(
            from: activity(
                [drive(1, read: 0, written: 0), drive(3, read: 0, written: 0, location: .file)], at: 0),
            to: activity(
                [
                    drive(1, read: 4_000_000, written: 2_000_000, bsdName: "disk0"),
                    drive(2, read: 9, written: 9), drive(3, read: 9, written: 9, location: .file),
                ], at: 2))
        let expected = DriveRates(
            id: 1, bsdName: "disk0", rates: DiskRates(readBytesPerSecond: 2_000_000, writeBytesPerSecond: 1_000_000))
        #expect(rates == [expected])
        let none = activity([drive(1, read: 0, written: 0)], at: 1)
        #expect(driveRates(from: none, to: none).isEmpty)
    }
}
