import Foundation

/// Formats network rates and totals with decimal (base-1000) units.
enum RateFormat {
    private static let placeholder = "—"
    private static let bytesPerKilobyte = 1_000.0
    private static let perSecondSuffix = "/s"

    /// A byte rate such as "12 kB/s" or "1.23 GB/s". Rates under 1 kB/s round to "0 kB/s",
    /// so the menu bar never flickers through single bytes. Negative input shows as zero;
    /// non-finite input yields "—".
    static func rate(_ bytesPerSecond: Double, locale: Locale = .autoupdatingCurrent) -> String {
        guard bytesPerSecond.isFinite else { return placeholder }
        let value = max(bytesPerSecond, 0)
        if value < bytesPerKilobyte {
            let kilobytes = Measurement(value: value / bytesPerKilobyte, unit: UnitInformationStorage.kilobytes)
            let style = Measurement<UnitInformationStorage>.FormatStyle(
                width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(0)))
            return kilobytes.formatted(style.locale(locale)) + perSecondSuffix
        }
        guard let bytes = Int64(exactly: value.rounded()) else { return placeholder }
        return byteStyle(locale).format(bytes) + perSecondSuffix
    }

    /// A byte count such as "3 MB".
    static func total(_ bytes: UInt64, locale: Locale = .autoupdatingCurrent) -> String {
        byteStyle(locale).format(Int64(clamping: bytes))
    }

    private static func byteStyle(_ locale: Locale) -> ByteCountFormatStyle {
        ByteCountFormatStyle(
            style: .decimal, allowedUnits: .all, spellsOutZero: false, includesActualByteCount: false, locale: locale)
    }
}
