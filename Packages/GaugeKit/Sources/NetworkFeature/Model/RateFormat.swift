import Foundation

/// The unit rates are shown in, chosen in Network Options. Stored raw values never change.
enum RateUnit: String, CaseIterable, Sendable {
    /// kB/s, MB/s or GB/s, whichever fits the rate.
    case automatic
    /// Always kB/s.
    case kilobytes
    /// Always MB/s.
    case megabytes
}

/// How rates are written: the unit and the number of decimal places.
struct RateFormatOptions: Equatable, Sendable {
    /// The unit.
    var unit: RateUnit
    /// Decimal places, 0 to 2; `nil` picks them per rate, as Gauge always has.
    var decimals: Int?

    /// Today's format: an automatic unit with at most three significant digits.
    static let standard = RateFormatOptions(unit: .automatic, decimals: nil)
}

/// Formats network rates and totals with decimal (base-1000) units.
enum RateFormat {
    private static let placeholder = "—"
    private static let bytesPerKilobyte = 1_000.0
    private static let perSecondSuffix = "/s"

    /// A byte rate with at most three significant digits below 1 MB/s, such as "1.2 kB/s",
    /// "12 kB/s" or "123 kB/s", then "1 MB/s", "12.3 MB/s" or "1.23 GB/s". Rates under
    /// 1 kB/s show "0 kB/s", so the menu bar never flickers through single bytes. Negative
    /// input shows as zero; non-finite input yields "—".
    ///
    /// With other `options`, the rate is written in the chosen unit (an automatic one is the
    /// largest of kB/s, MB/s and GB/s that keeps it at least 1) with the chosen decimals; a
    /// fixed unit without chosen decimals shows one below 10 and none from 10.
    static func rate(
        _ bytesPerSecond: Double, options: RateFormatOptions = .standard, locale: Locale = .autoupdatingCurrent
    ) -> String {
        guard bytesPerSecond.isFinite else { return placeholder }
        guard options != .standard else { return standardRate(bytesPerSecond, locale: locale) }
        let bytes = max(bytesPerSecond, 0)
        let unit = unit(for: bytes, options: options)
        let value = bytes / unit.bytes
        let decimals = options.decimals ?? (value < 9.95 ? 1 : 0)
        return measurement(value, unit: unit.storage, fractionLength: decimals, locale: locale)
    }

    /// A rate unit with its size in bytes.
    private typealias Unit = (storage: UnitInformationStorage, bytes: Double)
    private static let kilobyte: Unit = (.kilobytes, 1e3)
    private static let megabyte: Unit = (.megabytes, 1e6)
    private static let gigabyte: Unit = (.gigabytes, 1e9)

    private static func unit(for bytes: Double, options: RateFormatOptions) -> Unit {
        switch options.unit {
        case .kilobytes: return kilobyte
        case .megabytes: return megabyte
        case .automatic:
            // Move up once the rounded value would reach 1,000 of this unit.
            let roundingHalf = 0.5 / pow(10, Double(options.decimals ?? 0))
            if bytes / kilobyte.bytes < 1_000 - roundingHalf { return kilobyte }
            if bytes / megabyte.bytes < 1_000 - roundingHalf { return megabyte }
            return gigabyte
        }
    }

    private static func measurement(
        _ value: Double, unit: UnitInformationStorage, fractionLength: Int, locale: Locale
    ) -> String {
        let style = Measurement<UnitInformationStorage>.FormatStyle(
            width: .abbreviated, usage: .asProvided,
            numberFormatStyle: .number.precision(.fractionLength(fractionLength)))
        return Measurement(value: value, unit: unit).formatted(style.locale(locale)) + perSecondSuffix
    }

    /// Today's format; see ``rate(_:options:locale:)``.
    private static func standardRate(_ bytesPerSecond: Double, locale: Locale) -> String {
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
    static func steadyWidthTexts(
        options: RateFormatOptions = .standard, locale: Locale = .autoupdatingCurrent
    ) -> [String] {
        [rate(999_000, options: options, locale: locale), rate(99_900_000, options: options, locale: locale)]
    }

    /// Below this many kB/s a rate shows as "0 kB/s"; from it, as "1.0 kB/s".
    private static let smallestShownKilobytes = 0.95

    private static func kilobyteRate(_ kilobytes: Double, fractionLength: Int, locale: Locale) -> String {
        measurement(kilobytes, unit: .kilobytes, fractionLength: fractionLength, locale: locale)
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
