import Foundation

enum SenseLanguage {
    static let preferenceKey = "healthy.appLanguage"

    static var selectedCode: String {
        let choice = UserDefaults.standard.string(forKey: preferenceKey) ?? "system"
        if ["de", "en", "es", "fr"].contains(choice) { return choice }
        return deviceLanguageCode
    }

    static var deviceLanguageCode: String {
        let preferred = Locale.preferredLanguages.first.map(Locale.init(identifier:))
        switch preferred?.language.languageCode?.identifier {
        case "de": return "de"
        case "es": return "es"
        case "fr": return "fr"
        default: return "en"
        }
    }

    static var locale: Locale { Locale(identifier: selectedCode) }

    static var languageName: String {
        switch selectedCode {
        case "de": return "German"
        case "es": return "Spanish"
        case "fr": return "French"
        default: return "English"
        }
    }

    static func text(_ key: String) -> String {
        String(localized: String.LocalizationValue(key), locale: locale)
    }

    static func time(_ date: Date) -> String {
        date.formatted(.dateTime.hour().minute().locale(locale))
    }

    static func shortDate(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).day().locale(locale))
    }

    static func shortDateTime(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).day().hour().minute().locale(locale))
    }

    static func sleepDuration(_ hours: Double?) -> String {
        guard let hours, hours.isFinite, hours >= 0 else { return "–" }
        let totalMinutes = Int((hours * 60).rounded())
        let hourPart = totalMinutes / 60
        let minutePart = totalMinutes % 60
        return "\(hourPart) \(text("Std.")) \(minutePart) \(text("Min."))"
    }
}
