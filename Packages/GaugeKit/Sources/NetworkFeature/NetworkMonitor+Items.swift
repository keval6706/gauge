import Foundation
import GaugeUI
import SwiftUI

extension NetworkMonitor {
    /// The "Network" item showing ↓/↑ rates in every menu bar style, and the Country item
    /// (off by default), present only while the public address lookup knows the country.
    public var menuBarItems: [MenuBarItem] {
        [ratesItem, countryItem]
    }

    /// Reports the Country item appearing or going away.
    public func observeMenuBarItems(_ onChange: @escaping @MainActor () -> Void) {
        refresher.onCountryPresenceChange = onChange
    }

    /// The Country item's id.
    static let countryItemID = "network.country"

    private var ratesItem: MenuBarItem {
        MenuBarItem(
            id: "network", title: Self.displayName, caption: Self.displayName,
            summary: LocalizedStringResource(
                "Download and upload rates across Wi-Fi and Ethernet.", bundle: .networkFeature),
            symbolName: Self.symbolName, tint: .blue, defaultEnabled: true,
            warningRule: nil,
            formatThreshold: { RateFormat.rate($0) },
            reading: { [model] in Self.menuBarReading(model) })
    }

    private var countryItem: MenuBarItem {
        MenuBarItem(
            id: Self.countryItemID, title: LocalizedStringResource("Country", bundle: .networkFeature),
            caption: LocalizedStringResource("Country", bundle: .networkFeature),
            summary: LocalizedStringResource(
                "The flag of the country your public IP address is in. Needs \"Show public IP address\".",
                bundle: .networkFeature),
            symbolName: "flag", tint: .blue, defaultEnabled: false, supportedStyles: [.value],
            isPresent: preferences.showPublicAddress && refresher.countryCode != nil,
            reading: { [refresher] in Self.countryReading(refresher.countryCode) })
    }

    /// The Country reading: the flag emoji alone, which VoiceOver reads as the country's
    /// name in the user's language, for example "New Zealand".
    static func countryReading(_ countryCode: String?, locale: Locale = .autoupdatingCurrent) -> MenuBarReading {
        let flag = countryCode.flatMap(PublicAddressSection.flag)
        return MenuBarReading(
            valueText: flag, fraction: nil, warningValue: nil, valueLayout: .textOnly,
            spokenValue: flag == nil ? nil : countryCode.flatMap { locale.localizedString(forRegionCode: $0) })
    }

    /// The menu bar reading for `model`: ↓ download over ↑ upload, each as a fraction of
    /// the chart's peak. The single value, meter and graph use the larger direction
    /// (native-ui spec: a single value shows the larger rate). Never a warning.
    static func menuBarReading(_ model: NetworkModel) -> MenuBarReading {
        let usage = model.displayedUsage
        let peak = model.chartPeak
        let pair = MenuBarPair(
            top: half(symbol: "arrow.down", label: "Download", rate: usage?.download, peak: peak),
            bottom: half(symbol: "arrow.up", label: "Upload", rate: usage?.upload, peak: peak),
            reservedValueTexts: RateFormat.steadyWidthTexts())
        let history = zip(model.downloadHistory.elements, model.uploadHistory.elements).map { max($0, $1) }
        return MenuBarReading(
            valueText: usage.map { RateFormat.rate(max($0.download, $0.upload)) },
            fraction: usage.map { max($0.download, $0.upload) / peak },
            history: history, historyRange: 0...peak, warningValue: nil, pair: pair)
    }

    private static func half(
        symbol: String, label: String.LocalizationValue, rate: Double?, peak: Double
    ) -> MenuBarPair.Half {
        MenuBarPair.Half(
            symbol: symbol, label: LocalizedStringResource(label, bundle: .networkFeature),
            valueText: rate.map { RateFormat.rate($0) }, fraction: rate.map { $0 / peak })
    }
}
