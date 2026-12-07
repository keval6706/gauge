import Foundation

/// Formats network rates and totals with decimal (base-1000) units.
enum RateFormat {
    private static let placeholder = "—"
    private static let bytesPerKilobyte = 1_000.0
    private static let perSecondSuffix = "/s"

    /// A byte rate with at most three significant digits below 1 MB/s, such as "1.2 kB/s",
    /// "12 kB/s" or "123 kB/s", then "1 MB/s", "12.3 MB/s" or "1.23 GB/s". Rates under
    /// 1 kB/s show "0 kB/s", so the menu bar never flickers through single bytes. Negative
    /// input shows as zero; non-finite input yields "—".
    static func rate(_ bytesPerSecond: Double, locale: Locale = .autoupdatingCurrent) -> String {
        guard bytesPerSecond.isFinite else { return placeholder }
        let kilobytes = max(bytesPerSecond, 0) / bytesPerKilobyte
        if kilobytes < smallestShownKilobytes {
            return kilobyteRate(0, fractionLength: 0, locale: locale)
        }
        if kilobytes < 9.95 {
            return kilobyteRate(kilobytes, fractionLength: 1, locale: locale)
        }
        if kilobytes < 999.5 {
            return kilobyteRate(kilobytes, fractionLength: 0, locale: locale)
        }
        guard let bytes = Int64(exactly: (kilobytes * bytesPerKilobyte).rounded()) else { return placeholder }
        return byteStyle(locale).format(bytes) + perSecondSuffix
    }

    /// The widest rates the menu bar usually shows, "999 kB/s" and "99.9 MB/s": the
    /// network item's rate column is sized for them so it keeps one width.
    static func steadyWidthTexts(locale: Locale = .autoupdatingCurrent) -> [String] {
        [rate(999_000, locale: locale), rate(99_900_000, locale: locale)]
    }

    /// Below this many kB/s a rate shows as "0 kB/s"; from it, as "1.0 kB/s".
    private static let smallestShownKilobytes = 0.95

    private static func kilobyteRate(_ kilobytes: Double, fractionLength: Int, locale: Locale) -> String {
        let measurement = Measurement(value: kilobytes, unit: UnitInformationStorage.kilobytes)
        let style = Measurement<UnitInformationStorage>.FormatStyle(
            width: .abbreviated, usage: .asProvided,
            numberFormatStyle: .number.precision(.fractionLength(fractionLength)))
        return measurement.formatted(style.locale(locale)) + perSecondSuffix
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
