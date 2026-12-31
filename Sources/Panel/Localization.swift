import Foundation
import Observation
import PanelCore

/// Panel'in dili. Değişince açık olan ekranlar da hemen yeni dile geçer.
@Observable
final class Localization {
    static let shared = Localization()
    private static let key = "language"

    var language: Language { didSet { if language != oldValue { save() } } }

    private init() {
        language = UserDefaults.standard.string(forKey: Self.key).flatMap(Language.init)
            ?? .preferred(Locale.preferredLanguages, region: Locale.current.region?.identifier)
    }

    func save() {
        UserDefaults.standard.set(language.rawValue, forKey: Self.key)
        // Dosya seçme gibi macOS pencereleri sonraki açılıştan başlayarak aynı dilde gelir.
        UserDefaults.standard.set([language.rawValue], forKey: "AppleLanguages")
    }
}

/// Metinler iki dilde yan yana durur; biri değişince öbürü unutulmasın.
func t(_ turkish: String, _ english: String) -> String {
    Localization.shared.language == .turkish ? turkish : english
}

/// "%50" ya da "50%".
func percent(_ value: Double) -> String {
    let number = Int((value * 100).rounded())
    return t("%\(number)", "\(number)%")
}

/// Saat ve dakika, Mac'in 24 saat ayarına uyar.
func clock(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }

/// "0,5" ya da "0.5".
func decimal(_ value: Double) -> String {
    value.formatted(.number.precision(.fractionLength(1)).locale(Localization.shared.language.locale))
}
