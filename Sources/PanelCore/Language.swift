import Foundation

public enum Language: String, Codable, CaseIterable, Sendable {
    case turkish = "tr", english = "en"

    public var title: String { self == .turkish ? "Türkçe" : "English" }
    public var locale: Locale { Locale(identifier: self == .turkish ? "tr_TR" : "en_US") }

    /// İlk açılıştaki dil. Mac'ini İngilizce kullanan ama Türkçe bilen kişi de Türkçe başlar.
    public static func preferred(_ languages: [String], region: String?) -> Language {
        region == "TR" || languages.contains { $0.hasPrefix("tr") } ? .turkish : .english
    }
}
