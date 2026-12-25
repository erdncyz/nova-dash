import Foundation

/// The game speaks Turkish and English. iOS picks one from the app's `CFBundleLocalizations`;
/// every other device language gets English.
public enum Language {
    public static let isEnglish: Bool = {
        // Command line tools and tests have no localisations and keep the original Turkish.
        guard Bundle.main.localizations.contains(where: { $0.hasPrefix("tr") }) else { return false }
        return !(Bundle.main.preferredLocalizations.first ?? "en").hasPrefix("tr")
    }()
    public static let locale = Locale(identifier: isEnglish ? "en_US" : "tr_TR")
}

/// Picks the text for the current language.
public func L(_ tr: String, _ en: String) -> String { Language.isEnglish ? en : tr }
