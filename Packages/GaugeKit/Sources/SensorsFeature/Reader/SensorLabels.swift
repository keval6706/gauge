import Foundation
import GaugeCore

/// What part of the Mac a sensor measures. Case order is the display order.
public enum SensorCategory: String, Sendable, CaseIterable, Comparable {
    /// Processor cores.
    case cpu
    /// Graphics cores.
    case gpu
    /// Other parts of the system on a chip.
    case soc
    /// Unified memory.
    case memory
    /// The internal SSD.
    case storage
    /// The battery.
    case battery
    /// Sensors no label rule describes.
    case other

    /// The categories whose hottest sensor the Temperature menu bar item shows.
    static let hottestCategories: Set<SensorCategory> = [.cpu, .gpu, .soc]
    /// The categories the dropdown groups, in display order: every case except ``other``.
    static let groupedCases: [SensorCategory] = allCases.filter { $0 != .other }

    /// The category's name, for example "CPU".
    var displayName: LocalizedStringResource {
        switch self {
        case .cpu: LocalizedStringResource("CPU", bundle: .sensorsFeature)
        case .gpu: LocalizedStringResource("GPU", bundle: .sensorsFeature)
        case .soc: LocalizedStringResource("SoC", bundle: .sensorsFeature)
        case .memory: LocalizedStringResource("Memory", bundle: .sensorsFeature)
        case .storage: LocalizedStringResource("Storage", bundle: .sensorsFeature)
        case .battery: LocalizedStringResource("Battery", bundle: .sensorsFeature)
        case .other: LocalizedStringResource("Other", bundle: .sensorsFeature)
        }
    }

    /// Orders categories by their position in ``allCases``.
    public static func < (lhs: SensorCategory, rhs: SensorCategory) -> Bool {
        position(lhs) < position(rhs)
    }

    private static func position(_ category: SensorCategory) -> Int {
        allCases.firstIndex(of: category) ?? allCases.count
    }
}

/// Where a sensor's reading comes from.
public enum SensorSource: String, Sendable, Codable {
    /// The IOHIDEventSystem (named sensors such as `PMU tdie1`).
    case hid
    /// The System Management Controller (four-character keys such as `TB0T`).
    case smc
}

/// One line of `SensorLabels.json`: which raw sensor names it matches and how to label them.
struct SensorLabelRule: Decodable, Sendable, Equatable {
    /// How ``pattern`` is compared with a raw name.
    enum Match: String, Decodable, Sendable {
        /// The raw name equals the pattern.
        case exact
        /// The raw name starts with the pattern.
        case prefix
    }

    /// The `category` value that hides matching sensors.
    static let ignoredCategory = "ignore"

    let source: SensorSource
    let match: Match
    let pattern: String
    /// A String Catalog key; `{n}` stands for the sensor's number.
    let label: String
    /// A ``SensorCategory`` raw value, or `"ignore"`.
    let category: String
    /// Added to the number found after the pattern; `nil` means 0.
    let numberOffset: Int?

    /// Whether the rule applies to `rawName` from `source`.
    func matches(source: SensorSource, rawName: String) -> Bool {
        guard source == self.source else { return false }
        switch match {
        case .exact: return rawName == pattern
        case .prefix: return rawName.hasPrefix(pattern)
        }
    }
}

/// The decoded `SensorLabels.json`: generic rules, plus rules per model identifier.
struct SensorLabelTable: Decodable, Sendable {
    let version: Int
    let generic: [SensorLabelRule]
    let models: [String: [SensorLabelRule]]

    /// A table with no rules, so every sensor gets the fallbacks.
    static let empty = SensorLabelTable(version: 1, generic: [], models: [:])
}

/// Turns raw sensor names into user-facing labels and categories.
///
/// Rules for the Mac's model are tried first, then the generic rules; the first match
/// wins. A model's entry is authoritative for SMC keys: when the model has one, SMC
/// keys no rule matches are hidden; otherwise they are listed under ``SensorCategory/other``.
struct SensorLabeller: Sendable {
    private static let numberPlaceholder = "{n}"
    private static let logger = Log.logger(category: "sensors")

    private let rules: [SensorLabelRule]
    private let modelHasEntry: Bool

    /// Creates a labeller for `model` (a `hw.model` value such as `Mac16,5`).
    init(table: SensorLabelTable, model: String?) {
        let modelRules = model.flatMap { table.models[$0] }
        self.rules = (modelRules ?? []) + table.generic
        self.modelHasEntry = modelRules != nil
    }

    /// A labeller using the bundled `SensorLabels.json`. If it can't be read, logs the error
    /// and uses no rules, so sensors still show under their raw names.
    static func bundled(model: String?) -> SensorLabeller {
        do {
            guard let url = Bundle.module.url(forResource: "SensorLabels", withExtension: "json") else {
                throw CocoaError(.fileNoSuchFile)
            }
            let table = try JSONDecoder().decode(SensorLabelTable.self, from: Data(contentsOf: url))
            return SensorLabeller(table: table, model: model)
        } catch {
            logger.error("Can't read SensorLabels.json: \(String(describing: error), privacy: .public)")
            return SensorLabeller(table: .empty, model: model)
        }
    }

    /// The label and category for a raw sensor name, or `nil` if the sensor is hidden.
    func label(source: SensorSource, rawName: String) -> (name: String, category: SensorCategory)? {
        guard let rule = rules.first(where: { $0.matches(source: source, rawName: rawName) }) else {
            if source == .smc && modelHasEntry { return nil }
            return (rawName, .other)
        }
        guard rule.category != SensorLabelRule.ignoredCategory else { return nil }
        return (Self.name(for: rule, rawName: rawName), SensorCategory(rawValue: rule.category) ?? .other)
    }

    /// The rule's localized label with `{n}` replaced by the sensor's number, or removed
    /// (with the space before it) when the raw name has no number after the pattern.
    private static func name(for rule: SensorLabelRule, rawName: String) -> String {
        let localized = Bundle.module.localizedString(forKey: rule.label, value: rule.label, table: nil)
        guard localized.contains(numberPlaceholder) else { return localized }
        let rest = rawName.dropFirst(rule.pattern.count).drop { !$0.isASCIIDigit }
        guard let number = Int(rest.prefix(while: \.isASCIIDigit)) else {
            return
                localized
                .replacingOccurrences(of: " " + numberPlaceholder, with: "")
                .replacingOccurrences(of: numberPlaceholder, with: "")
        }
        return localized.replacingOccurrences(of: numberPlaceholder, with: String(number + (rule.numberOffset ?? 0)))
    }
}

extension Character {
    /// Whether the character is one of the ASCII digits 0–9.
    fileprivate var isASCIIDigit: Bool { isASCII && isWholeNumber }
}
