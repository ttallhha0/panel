import Foundation

/// Yan şeritlerle ayarlananlar: solda parlaklık, sağda ses.
public enum Level: String, Codable, CaseIterable, Sendable {
    case brightness, volume
}

/// Alt şeridi boydan boya kaydırınca yapılanlar.
public enum SwipeAction: String, Codable, CaseIterable, Sendable {
    /// Soldan sağa.
    case quitApps
    /// Sağdan sola.
    case shutDown
}

public struct PanelConfig: Codable, Equatable, Sendable {
    public var brightnessEnabled = true
    public var volumeEnabled = true
    public var brightnessSensitivity = 1.2
    public var volumeSensitivity = 1.2
    public var quitAppsEnabled = true
    public var shutDownEnabled = true

    public init() {}

    // Eksik ya da bozuk alanlar varsayılana düşer; yeni ayar eklemek eski kaydı bozmaz.
    public init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ value: inout T) {
            if let stored = try? c.decodeIfPresent(T.self, forKey: key) { value = stored }
        }
        read(.brightnessEnabled, &brightnessEnabled)
        read(.volumeEnabled, &volumeEnabled)
        read(.brightnessSensitivity, &brightnessSensitivity)
        read(.volumeSensitivity, &volumeSensitivity)
        read(.quitAppsEnabled, &quitAppsEnabled)
        read(.shutDownEnabled, &shutDownEnabled)
    }
}
