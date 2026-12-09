import GaugeCore
import GaugeUI

// MARK: - VoiceOver

extension StatusBarController {
    /// What VoiceOver calls an instance: the item's title, and for an extra instance (not the
    /// item's own) its style too, so several of one item can be told apart: "CPU, Graph".
    static func accessibilityLabel(_ instance: MenuBarInstance, item: MenuBarItem, options: MenuBarOptions)
        -> String
    {
        let title = String(localized: item.title)
        guard instance.id != instance.templateID else { return title }
        let style = String(localized: options.style.displayName)
        return String(localized: "\(title), \(style)")
    }
}
