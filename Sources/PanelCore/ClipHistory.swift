import Foundation

/// Kopyalanan bir şey. Asıl içerik ayrı dosyada durur; burada listede görünen ve aranan kısım var.
public struct ClipEntry: Codable, Identifiable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable { case text, link, image, files }

    public var id: UUID
    public var kind: Kind
    public var text: String
    /// Aynı içerik ikinci kez kopyalanınca listede tekrar etmesin diye.
    public var fingerprint: String
    public var date: Date
    /// Kopyalandığı uygulamanın kimliği.
    public var source: String?

    public init(id: UUID = UUID(), kind: Kind, text: String, fingerprint: String, date: Date = Date(), source: String? = nil) {
        self.id = id
        self.kind = kind
        self.text = text
        self.fingerprint = fingerprint
        self.date = date
        self.source = source
    }

    public static func kind(of text: String) -> Kind {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let isLink = text.range(of: #"^https?://[^\s]+$"#, options: [.regularExpression, .caseInsensitive]) != nil
        return isLink ? .link : .text
    }
}

/// En yeni başta. Sınırı aşınca en eskiler düşer.
public struct ClipHistory: Equatable, Sendable {
    public private(set) var entries: [ClipEntry]
    public let limit: Int

    public init(entries: [ClipEntry] = [], limit: Int = 200) {
        self.entries = Array(entries.prefix(limit))
        self.limit = limit
    }

    /// Listeden düşenleri döndürür; içerik dosyaları silinebilsin diye.
    public mutating func add(_ entry: ClipEntry) -> [UUID] {
        var dropped = entries.filter { $0.fingerprint == entry.fingerprint }.map(\.id)
        entries.removeAll { $0.fingerprint == entry.fingerprint }
        entries.insert(entry, at: 0)
        if entries.count > limit {
            dropped += entries[limit...].map(\.id)
            entries.removeLast(entries.count - limit)
        }
        return dropped
    }

    /// Yeniden kullanılan öğe başa geçer.
    public mutating func touch(_ id: UUID, date: Date = Date()) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        var entry = entries.remove(at: index)
        entry.date = date
        entries.insert(entry, at: 0)
    }

    public mutating func remove(_ id: UUID) { entries.removeAll { $0.id == id } }

    /// Yazılan her sözcüğü içeren öğeler, sıraları bozulmadan.
    public func search(_ query: String, in text: (ClipEntry) -> String = { $0.text }) -> [ClipEntry] {
        let words = Matcher.fold(query).split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return entries }
        return entries.filter { entry in
            let text = Matcher.fold(text(entry))
            return words.allSatisfy { text.contains($0) }
        }
    }
}
