import Foundation

public enum Strip: String, Codable, CaseIterable, Sendable {
    case left, right, top, bottom
    public var isVertical: Bool { self == .left || self == .right }
}

/// İleri: yukarı ya da sağa. Geri: aşağı ya da sola.
public enum Direction: String, Codable, CaseIterable, Sendable {
    case forward, backward
}

public enum Corner: String, Codable, CaseIterable, Sendable {
    case topLeft, topRight, bottomLeft, bottomRight
}

/// Kaydırdıkça değişen ayarlar.
public enum Dial: String, Codable, CaseIterable, Sendable {
    case brightness, volume, keyboardLight, seek
}

/// Bir hareketle bir kez yapılan işler.
public enum ActionKind: String, Codable, CaseIterable, Sendable {
    case none
    case openApp, openURL, openFile, runShortcut
    case quitApp, quitFrontApp, quitAllApps
    case playPause, nextTrack, previousTrack, muteOutput, muteMic, setVolume
    case setBrightness, darkMode, nightShift, trueTone, screenSaver, displaySleep
    case searchBar, clipboardHistory
    case lockScreen, screenshot, missionControl, showDesktop, keepAwake, sleep, restart, shutDown

    /// Çalışabilmesi için neyin seçilmesi gerektiği.
    public enum Need: Sendable { case nothing, app, url, file, shortcut, amount }

    public var need: Need {
        switch self {
        case .openApp, .quitApp: .app
        case .openURL: .url
        case .openFile: .file
        case .runShortcut: .shortcut
        case .setVolume, .setBrightness: .amount
        default: .nothing
        }
    }

    /// Köşede yanlışlıkla çalışırsa işi bölen, geri alınamayan işler. Daha uzun basmak gerekir.
    public var isDrastic: Bool { [.quitAllApps, .restart, .shutDown].contains(self) }
}

public struct ActionConfig: Codable, Equatable, Sendable {
    public var kind: ActionKind
    /// Uygulama ya da dosya yolu, web adresi veya kestirme adı.
    public var target: String?
    /// 0...1, yalnızca "şu değere getir" işlerinde.
    public var amount: Double?

    public init(_ kind: ActionKind, target: String? = nil, amount: Double? = nil) {
        self.kind = kind
        self.target = target
        self.amount = amount
    }

    /// Seçimi yarım kalmış bir iş hareketi hiç başlatmaz.
    public var isReady: Bool {
        switch kind.need {
        case .nothing: kind != .none
        case .amount: true
        case .url: url != nil
        case .app, .file, .shortcut: target?.isEmpty == false
        }
    }

    /// "youtube.com" gibi yazılan adresi tamamlar.
    public var url: URL? {
        guard let text = target?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty, !text.contains(" ") else { return nil }
        let hasScheme = text.range(of: "^[A-Za-z][A-Za-z0-9+.-]*:(//|[^0-9])", options: .regularExpression) != nil
        guard let url = URL(string: hasScheme ? text : "https://" + text) else { return nil }
        if url.scheme == "http" || url.scheme == "https" {
            guard let host = url.host, host.contains(".") || host == "localhost" else { return nil }
        }
        return url
    }
}

public struct StripConfig: Codable, Equatable, Sendable {
    public enum Mode: String, Codable, CaseIterable, Sendable { case dial, actions, off }

    public var mode: Mode
    public var dial: Dial
    public var sensitivity: Double
    public var forward: ActionConfig
    public var backward: ActionConfig

    public init(
        mode: Mode, dial: Dial, sensitivity: Double = 1.2,
        forward: ActionConfig = .init(.none), backward: ActionConfig = .init(.none)
    ) {
        self.mode = mode
        self.dial = dial
        self.sensitivity = sensitivity
        self.forward = forward
        self.backward = backward
    }

    public subscript(direction: Direction) -> ActionConfig {
        get { direction == .forward ? forward : backward }
        set { if direction == .forward { forward = newValue } else { backward = newValue } }
    }
}

public struct PanelConfig: Codable, Equatable, Sendable {
    public var left = StripConfig(mode: .dial, dial: .brightness)
    public var right = StripConfig(mode: .dial, dial: .volume)
    public var top = StripConfig(mode: .dial, dial: .seek, sensitivity: 1)
    public var bottom = StripConfig(mode: .actions, dial: .keyboardLight, forward: .init(.quitAllApps), backward: .init(.shutDown))
    // Alt köşelere avuç içi ve başparmak değebildiği için onlar boş gelir.
    public var topLeft = ActionConfig(.lockScreen)
    public var topRight = ActionConfig(.screenshot)
    public var bottomLeft = ActionConfig(.none)
    public var bottomRight = ActionConfig(.none)
    /// Köşedeki işin çalışması için parmağın duracağı süre, saniye.
    public var holdTime = 0.5

    public init() {}

    public subscript(strip: Strip) -> StripConfig {
        get {
            switch strip {
            case .left: left
            case .right: right
            case .top: top
            case .bottom: bottom
            }
        }
        set {
            switch strip {
            case .left: left = newValue
            case .right: right = newValue
            case .top: top = newValue
            case .bottom: bottom = newValue
            }
        }
    }

    public subscript(corner: Corner) -> ActionConfig {
        get {
            switch corner {
            case .topLeft: topLeft
            case .topRight: topRight
            case .bottomLeft: bottomLeft
            case .bottomRight: bottomRight
            }
        }
        set {
            switch corner {
            case .topLeft: topLeft = newValue
            case .topRight: topRight = newValue
            case .bottomLeft: bottomLeft = newValue
            case .bottomRight: bottomRight = newValue
            }
        }
    }

    public func holdTime(for corner: Corner) -> Double {
        self[corner].kind.isDrastic ? max(holdTime, 1.5) : holdTime
    }

    /// Şu an bir harekete bağlı ve çalışabilecek bütün işler.
    public var activeActions: [ActionConfig] {
        let strips = Strip.allCases.map { self[$0] }.filter { $0.mode == .actions }.flatMap { [$0.forward, $0.backward] }
        return (strips + Corner.allCases.map { self[$0] }).filter(\.isReady)
    }

    // MARK: - Kayıt

    private enum CodingKeys: String, CodingKey {
        case left, right, top, bottom, topLeft, topRight, bottomLeft, bottomRight, holdTime
    }

    /// 1.2'deki daire hareketinin işleri üst köşelere geçer.
    private enum CircleKeys: String, CodingKey { case clockwise, counterclockwise }

    /// 1.1 ve öncesinin düz ayarları.
    private enum LegacyKeys: String, CodingKey {
        case brightnessEnabled, volumeEnabled, seekEnabled, quitAppsEnabled, shutDownEnabled
        case brightnessSensitivity, volumeSensitivity, seekSensitivity
    }

    // Eksik ya da bozuk alanlar varsayılana düşer; yeni ayar eklemek eski kaydı bozmaz.
    public init(from decoder: Decoder) throws {
        self.init()
        let old = try decoder.container(keyedBy: LegacyKeys.self)
        func flag(_ key: LegacyKeys) -> Bool { (try? old.decodeIfPresent(Bool.self, forKey: key)) != false }
        func number(_ key: LegacyKeys, _ value: inout Double) {
            if let stored = try? old.decodeIfPresent(Double.self, forKey: key) { value = stored }
        }
        number(.brightnessSensitivity, &left.sensitivity)
        number(.volumeSensitivity, &right.sensitivity)
        number(.seekSensitivity, &top.sensitivity)
        if !flag(.brightnessEnabled) { left.mode = .off }
        if !flag(.volumeEnabled) { right.mode = .off }
        if !flag(.seekEnabled) { top.mode = .off }
        if !flag(.quitAppsEnabled) { bottom.forward = .init(.none) }
        if !flag(.shutDownEnabled) { bottom.backward = .init(.none) }

        let c = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ value: inout T) {
            if let stored = try? c.decodeIfPresent(T.self, forKey: key) { value = stored }
        }
        read(.left, &left)
        read(.right, &right)
        read(.top, &top)
        read(.bottom, &bottom)
        let circle = try decoder.container(keyedBy: CircleKeys.self)
        if let stored = try? circle.decodeIfPresent(ActionConfig.self, forKey: .clockwise) { topLeft = stored }
        if let stored = try? circle.decodeIfPresent(ActionConfig.self, forKey: .counterclockwise) { topRight = stored }
        read(.topLeft, &topLeft)
        read(.topRight, &topRight)
        read(.bottomLeft, &bottomLeft)
        read(.bottomRight, &bottomRight)
        read(.holdTime, &holdTime)
    }
}
