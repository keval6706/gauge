import AppKit
import GaugeCore
import GaugeUI
import SwiftUI

/// The output device in use, its volume and mute, and switching between outputs.
///
/// Unlike the other modules it doesn't sample on the shared timer: Core Audio reports every
/// change, so the model follows those while the module is started.
public final class SoundMonitor: Feature {
    /// Stable identifier, `"sound"`.
    public static let id: FeatureID = "sound"
    /// User-visible name.
    public static let displayName = LocalizedStringResource("Sound", bundle: .soundFeature)
    /// SF Symbol shown in Settings.
    public static let symbolName = "speaker.wave.2.fill"

    /// The Volume item's id.
    static let volumeItemID = "sound.volume"
    /// Bundle identifier of Audio MIDI Setup, in the dropdown's apps row by default.
    static let audioMIDISetupBundleID = "com.apple.audio.AudioMIDISetup"
    static let soundSettingsURL =
        URL(string: "x-apple.systempreferences:com.apple.Sound-Settings.extension")
        ?? URL(fileURLWithPath: "/System/Applications/System Settings.app")

    private static let logger = Log.logger(category: "sound")

    let model: SoundModel
    let preferences: SoundPreferences
    /// The dropdown's sections and apps row, edited in Edit Dropdown.
    public let dropdownCustomization: DropdownCustomization?

    /// Creates the feature on the real audio system.
    public convenience init() {
        self.init(hardware: SystemSoundHardware(), preferences: SoundPreferences())
    }

    init(hardware: any SoundHardware, preferences: SoundPreferences, settings: SettingsStore = SettingsStore()) {
        self.model = SoundModel(hardware: hardware)
        self.preferences = preferences
        self.dropdownCustomization = SoundDropdown.customization(settings: settings)
        model.onHeadphonesDisconnected = { [weak self] in self?.headphonesDisconnected() }
    }

    /// Every Mac has an audio system.
    public var isAvailable: Bool { true }

    /// The Volume item, off until added.
    public var menuBarItems: [MenuBarItem] {
        let volume = MenuBarItem(
            id: Self.volumeItemID, title: LocalizedStringResource("Volume", bundle: .soundFeature),
            caption: Self.displayName,
            summary: LocalizedStringResource("The volume of the output in use.", bundle: .soundFeature),
            symbolName: Self.symbolName, tint: .pink, defaultEnabled: false,
            supportedStyles: [.value, .labelValue, .bar, .ring],
            reading: { [model] in Self.menuBarReading(model) })
        return [volume]
    }

    /// The volume as a percent, with a speaker that shows it and mute.
    static func menuBarReading(_ model: SoundModel) -> MenuBarReading {
        let volume = model.volume
        let shown = model.isMuted ? 0 : volume
        return MenuBarReading(
            valueText: volume.map { Formatters.percent(Double($0)) }, fraction: shown.map(Double.init),
            warningValue: nil, symbolName: SoundRules.speakerSymbol(volume: volume, isMuted: model.isMuted),
            spokenStatus: model.isMuted ? String(localized: "muted", bundle: .module) : nil,
            reservedValueTexts: [Formatters.percent(1)])
    }

    public var detailView: AnyView {
        AnyView(SoundDetailView(model: model, customization: dropdownCustomization))
    }

    public var settingsView: AnyView? {
        AnyView(SoundSettingsView(preferences: preferences))
    }

    public var menuItems: [DropdownMenuItem] {
        let openSettings = DropdownMenuItem(
            id: "soundSettings", title: LocalizedStringResource("Open Sound Settings…", bundle: .soundFeature)
        ) {
            if !NSWorkspace.shared.open(Self.soundSettingsURL) {
                Self.logger.error("Couldn't open Sound Settings")
            }
        }
        return [openSettings]
    }

    /// Next Sound Output: switches to the next output, wrapping round.
    public var shortcuts: [FeatureShortcut] {
        let nextOutput = FeatureShortcut(
            id: Self.nextOutputShortcutID, title: LocalizedStringResource("Next Sound Output", bundle: .soundFeature)
        ) { [weak self] in self?.selectNextOutput() }
        return [nextOutput]
    }

    /// The Next Sound Output shortcut's saved name.
    static let nextOutputShortcutID = "sound.nextOutput"

    /// Sound records no history.
    public func historyValues() -> [HistoryValue] { [] }

    /// Starts following the audio system; the shared timer isn't used.
    public func start(sampler: Sampler) {
        model.start()
    }

    public func stop() {
        model.stop()
    }

    public func detailDidOpen() {
        model.refresh()
    }

    public func detailDidClose() {}

    /// Switches to the next output, for the Next Output shortcut.
    func selectNextOutput() {
        // The model only follows changes while an item shows, so read the outputs first.
        model.refresh()
        model.selectNextOutput()
    }

    private func headphonesDisconnected() {
        guard preferences.lowersOnHeadphonesDisconnect else { return }
        model.lowerVolume(to: Float(preferences.disconnectVolume))
    }
}
