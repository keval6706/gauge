/// Ids of menu bar item instances.
///
/// A feature's menu bar item is a template; each copy of it in the menu bar is an instance
/// with its own style and options. The first instance keeps the template's id, so settings
/// saved before instances existed still apply to it; further instances are numbered
/// `"<template id>#2"`, `"#3"`… Spacers are instances of the app's own `"spacer"` template.
public enum MenuBarInstanceID {
    /// The template id of spacers, which belong to no feature.
    public static let spacerTemplateID = "spacer"

    /// The id of the Combined item, which shows readings of several items side by side.
    public static let combinedID = "combined"

    private static let separator: Character = "#"

    /// The id of the template `instanceID` is a copy of: the part before `#`.
    public static func templateID(of instanceID: String) -> String {
        instanceID.split(separator: separator, maxSplits: 1, omittingEmptySubsequences: false)
            .first.map(String.init) ?? instanceID
    }

    /// Whether `id` names a spacer.
    public static func isSpacer(_ id: String) -> Bool {
        templateID(of: id) == spacerTemplateID
    }

    /// The id for a new instance of `templateID`: the template's own id when no instance
    /// has it, otherwise the lowest free `"<template id>#n"` from 2.
    public static func next(for templateID: String, taken: some Collection<String>) -> String {
        let taken = Set(taken)
        guard taken.contains(templateID) else { return templateID }
        var number = 2
        while taken.contains("\(templateID)\(separator)\(number)") { number += 1 }
        return "\(templateID)\(separator)\(number)"
    }
}
