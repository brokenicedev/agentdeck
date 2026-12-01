import Foundation

/// Languages the user can pick in Settings. English is the default.
public enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case english = "en"
    case italian = "it"

    public var id: String { rawValue }

    /// Always shown in its own language, so it can be found whatever the current language is.
    public var displayName: String {
        switch self {
        case .english: "English"
        case .italian: "Italiano"
        }
    }

    public var locale: Locale { Locale(identifier: rawValue) }
}

/// In-app localization. The language is chosen inside the app (not from macOS settings),
/// so strings are looked up in code: English text is the key, other languages are dictionaries.
public enum Localization {
    /// Current language. Set by the app at launch and when the user changes it in Settings.
    nonisolated(unsafe) public static var language: AppLanguage = .english

    public static var locale: Locale { language.locale }

    static func translation(for key: String) -> String {
        switch language {
        case .english: key
        case .italian: italianStrings[key] ?? key
        }
    }
}

/// Translates an English string into the current language.
/// Placeholders `{1}`, `{2}`… are replaced by `arguments` in order (translations may reorder them).
public func tr(_ key: String, _ arguments: String...) -> String {
    var text = Localization.translation(for: key)
    for (index, argument) in arguments.enumerated() {
        text = text.replacingOccurrences(of: "{\(index + 1)}", with: argument)
    }
    return text
}

/// Same as `tr`, choosing between singular and plural by `count` (which is also passed as `{1}`).
public func trCount(_ count: Int, one: String, other: String, _ arguments: String...) -> String {
    var text = Localization.translation(for: count == 1 ? one : other)
    for (index, argument) in ([String(count)] + arguments).enumerated() {
        text = text.replacingOccurrences(of: "{\(index + 1)}", with: argument)
    }
    return text
}
