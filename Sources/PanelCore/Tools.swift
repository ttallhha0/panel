import Foundation

/// Her yerde çalışan klavye kısayolu.
public struct Shortcut: Codable, Equatable, Hashable, Sendable {
    public struct Modifiers: OptionSet, Codable, Hashable, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let control = Modifiers(rawValue: 1)
        public static let option = Modifiers(rawValue: 2)
        public static let shift = Modifiers(rawValue: 4)
        public static let command = Modifiers(rawValue: 8)

        public var symbols: String {
            [(Modifiers.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")].filter { contains($0.0) }.map(\.1).joined()
        }
    }

    public var key: UInt16
    public var modifiers: Modifiers

    public init(key: UInt16, _ modifiers: Modifiers) {
        self.key = key
        self.modifiers = modifiers
    }

    public static let commandSpace = Shortcut(key: 49, .command)
    private static let functionKeys: Set<UInt16> = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111, 105, 107, 113, 106, 64, 79, 80, 90]
    /// Harf ve rakam olmayan, tek ⌘ ile de serbest olan tuş: boşluk.
    private static let space: UInt16 = 49

    public enum Problem: Equatable, Sendable { case needsModifier, usedByApps, typesCharacter }

    /// Global kısayol o tuşu bütün uygulamalardan alır; ⌘C gibi bir şey seçilirse kopyalama her yerde bozulur.
    public var problem: Problem? {
        if Self.functionKeys.contains(key) { return nil }
        if modifiers.isDisjoint(with: [.command, .control, .option]) { return .needsModifier }
        if modifiers == .command, key != Self.space { return .usedByApps }
        // ⌥ ile harfler @, # gibi karakterler yazar.
        if modifiers.isSubset(of: [.option, .shift]), key != Self.space { return .typesCharacter }
        return nil
    }
}

public enum WebEngine: String, Codable, CaseIterable, Sendable {
    case google, duckDuckGo, bing, yandex

    public var title: String {
        switch self {
        case .google: "Google"
        case .duckDuckGo: "DuckDuckGo"
        case .bing: "Bing"
        case .yandex: "Yandex"
        }
    }

    public func url(for query: String) -> URL? {
        let base = switch self {
        case .google: "https://www.google.com/search?q="
        case .duckDuckGo: "https://duckduckgo.com/?q="
        case .bing: "https://www.bing.com/search?q="
        case .yandex: "https://yandex.com.tr/search/?text="
        }
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return query.addingPercentEncoding(withAllowedCharacters: allowed).flatMap { URL(string: base + $0) }
    }
}

/// Kullanıcının bir işe bağladığı klavye kısayolu.
public struct Hotkey: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var shortcut: Shortcut?
    public var action: ActionConfig

    public init(id: UUID = UUID(), shortcut: Shortcut? = nil, action: ActionConfig) {
        self.id = id
        self.shortcut = shortcut
        self.action = action
    }

    public var isReady: Bool { shortcut != nil && action.isReady }
    /// Tuşu da işi de seçilmemiş; saklamaya değmez.
    public var isEmpty: Bool { shortcut == nil && !action.isReady }
}

public struct ToolsConfig: Codable, Equatable, Sendable {
    public var searchEnabled = true
    public var searchShortcut: Shortcut? = .commandSpace
    public var engine = WebEngine.google

    /// Kullanıcı kısayol seçene kadar hiçbir kopya kaydedilmez.
    public var clipboardEnabled = false
    public var clipboardShortcut: Shortcut?
    public var pastesDirectly = false

    public var copiesScreenshots = true
    /// Panel'in panoya koyduğu fotoğraf ilk ⌘V'den sonra panodan kalkar.
    public var pastesPhotosOnce = true

    public var hotkeys: [Hotkey] = []

    /// Uyanık kalma süresi, dakika. 0: kapatana kadar.
    public var awakeMinutes = 0
    public var awakeLetsDisplaySleep = false

    public init() {}

    private enum CodingKeys: String, CodingKey {
        case searchEnabled, searchShortcut, engine, clipboardEnabled, clipboardShortcut, pastesDirectly, copiesScreenshots, pastesPhotosOnce
        case awakeMinutes, awakeLetsDisplaySleep, hotkeys
    }

    /// Bir kısayolu iki işe birden vermemek için: `except` dışındaki her kısayol.
    public func usedShortcuts(except: Shortcut?) -> Set<Shortcut> {
        Set(([searchShortcut, clipboardShortcut] + hotkeys.map(\.shortcut)).compactMap { $0 }.filter { $0 != except })
    }

    /// Okunamayan tek bir kısayol öbürlerini de götürmesin.
    private struct Readable: Decodable {
        let hotkey: Hotkey?
        init(from decoder: Decoder) { hotkey = try? Hotkey(from: decoder) }
    }

    // Kısayolu kaldırmak "yok" olarak kaydedilir, yoksa sonraki açılışta varsayılan geri gelirdi.
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(searchEnabled, forKey: .searchEnabled)
        try c.encode(searchShortcut, forKey: .searchShortcut)
        try c.encode(engine, forKey: .engine)
        try c.encode(clipboardEnabled, forKey: .clipboardEnabled)
        try c.encode(clipboardShortcut, forKey: .clipboardShortcut)
        try c.encode(pastesDirectly, forKey: .pastesDirectly)
        try c.encode(copiesScreenshots, forKey: .copiesScreenshots)
        try c.encode(pastesPhotosOnce, forKey: .pastesPhotosOnce)
        try c.encode(hotkeys, forKey: .hotkeys)
        try c.encode(awakeMinutes, forKey: .awakeMinutes)
        try c.encode(awakeLetsDisplaySleep, forKey: .awakeLetsDisplaySleep)
    }

    public init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ value: inout T) {
            if c.contains(key), let stored = try? c.decode(T.self, forKey: key) { value = stored }
        }
        read(.searchEnabled, &searchEnabled)
        read(.searchShortcut, &searchShortcut)
        read(.engine, &engine)
        read(.clipboardEnabled, &clipboardEnabled)
        read(.clipboardShortcut, &clipboardShortcut)
        read(.pastesDirectly, &pastesDirectly)
        read(.copiesScreenshots, &copiesScreenshots)
        read(.pastesPhotosOnce, &pastesPhotosOnce)
        var stored: [Readable] = []
        read(.hotkeys, &stored)
        hotkeys = stored.compactMap(\.hotkey)
        read(.awakeMinutes, &awakeMinutes)
        read(.awakeLetsDisplaySleep, &awakeLetsDisplaySleep)
    }
}
