import Foundation

/// Typing while the switcher is open filters it by window title and app name.
enum SwitcherSearch {
    /// The longest query kept.
    static let maximumLength = 64

    /// `query` with a typed `text` added: control characters and line breaks are dropped and
    /// the query stops growing at 64 characters.
    static func appending(_ text: String, to query: String) -> String {
        let typed = String(text.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) })
        return String((query + typed).prefix(maximumLength))
    }

    /// The indexes of `entries` that match `query`: every word of it appears in the entry's
    /// title or app name, ignoring case and accents. An empty query matches all.
    static func matches(_ query: String, in entries: [SwitcherWindow]) -> [Int] {
        let words = query.split(whereSeparator: \.isWhitespace).map { fold(String($0)) }
        guard !words.isEmpty else { return Array(entries.indices) }
        return entries.indices.filter { index in
            let entry = entries[index]
            let text = fold(entry.displayTitle + " " + entry.appName)
            return words.allSatisfy { text.contains($0) }
        }
    }

    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }
}
