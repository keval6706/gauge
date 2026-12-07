import Foundation

/// Builds the Updates section's status line, for example
/// "Gauge 1.0 · last checked today at 09:12".
enum UpdateStatusFormatter {
    /// The status line for `version`, last checked at `lastChecked` (nil when never),
    /// with "today" and "yesterday" measured from `now` in `calendar`.
    static func statusLine(
        version: String, lastChecked: Date?, now: Date, calendar: Calendar, locale: Locale
    ) -> String {
        guard let lastChecked else {
            return String(localized: "Gauge \(version) · never checked")
        }
        let when = relativeDescription(of: lastChecked, now: now, calendar: calendar, locale: locale)
        return String(localized: "Gauge \(version) · last checked \(when)")
    }

    /// "today at 09:12", "yesterday at 18:40", or a medium date and short time.
    ///
    /// `DateFormatter`'s relative formatting always measures from the real current day, so
    /// the day is worked out here against the injected `now`.
    private static func relativeDescription(
        of date: Date, now: Date, calendar: Calendar, locale: Locale
    ) -> String {
        var timeStyle = Date.FormatStyle.dateTime.hour().minute()
        timeStyle.calendar = calendar
        timeStyle.locale = locale
        timeStyle.timeZone = calendar.timeZone
        let time = date.formatted(timeStyle)

        if calendar.isDate(date, inSameDayAs: now) {
            return String(localized: "today at \(time)")
        }
        if let dayBefore = calendar.date(byAdding: .day, value: -1, to: now),
            calendar.isDate(date, inSameDayAs: dayBefore)
        {
            return String(localized: "yesterday at \(time)")
        }
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = locale
        formatter.timeZone = calendar.timeZone
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        formatter.formattingContext = .middleOfSentence
        return formatter.string(from: date)
    }
}
