import Foundation

/// Yazılanı adlarla eşleştirir. Büyük-küçük harfe ve Türkçe harflere takılmaz: "muzik" → "Müzik".
public enum Matcher {
    private static let turkish = Locale(identifier: "tr_TR")

    public static func fold(_ text: String) -> String {
        text.lowercased(with: turkish)
            .replacingOccurrences(of: "ı", with: "i")
            .folding(options: .diacriticInsensitive, locale: turkish)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Yüksek puan daha iyi; eşleşmiyorsa nil. İki metin de `fold` edilmiş olmalı.
    public static func score(_ query: String, in name: String) -> Int? {
        guard !query.isEmpty else { return nil }
        if name == query { return 100 }
        if name.hasPrefix(query) { return 90 }
        let words = name.split { !$0.isLetter && !$0.isNumber }
        if words.contains(where: { $0.hasPrefix(query) }) || name.contains(" " + query) { return 75 }
        if query.count > 1, String(words.compactMap(\.first)).hasPrefix(query) { return 60 } // vsc → Visual Studio Code
        return query.count > 2 && name.contains(query) ? 40 : nil
    }
}
