import AppKit
import Bridge
import Observation
import PanelCore

/// Kaydırarak ayarlanan seviyelerin donanım tarafı. Sarma burada değil, çünkü bir seviyesi yok.
@MainActor
enum Levels {
    static func read(_ dial: Dial) -> Double? {
        var value: Float = 0
        switch dial {
        case .brightness: return PBBrightnessGet(display, &value) ? Double(value) : nil
        case .volume: return Audio.volume.map(Double.init)
        case .keyboardLight: return PBKeyboardLightGet(&value) ? Double(value) : nil
        case .seek: return nil
        }
    }

    static func write(_ dial: Dial, _ value: Double) {
        switch dial {
        case .brightness: _ = PBBrightnessSet(display, Float(value))
        case .volume: Audio.volume = Float(value)
        case .keyboardLight: _ = PBKeyboardLightSet(Float(value))
        case .seek: break
        }
    }

    private static var display: CGDirectDisplayID {
        var ids = [CGDirectDisplayID](repeating: 0, count: 8)
        var count: UInt32 = 0
        CGGetOnlineDisplayList(8, &ids, &count)
        return ids.prefix(Int(count)).first { CGDisplayIsBuiltin($0) != 0 } ?? CGMainDisplayID()
    }
}

@MainActor
@Observable
final class AppModel {
    var config: PanelConfig {
        didSet { if config != oldValue { save(); onConfigChange() } }
    }
    private(set) var levels: [Dial: Double] = [:]
    private(set) var muted = false
    var permission = LoginWindow.permission
    enum Tab { case gestures, tools }
    /// Ayar panelinde açık olan bölüm.
    var tab = Tab.gestures
    /// Klavye kısayolları listesi kapalı durur, başlığına tıklanınca açılır. Ayarlar kapanınca yine kapanır.
    var showsHotkeys = false
    /// Doğrudan yapıştırma izni.
    var canPaste = AXIsProcessTrusted()
    var canReadScreenshots = true
    var showsPreview = ScreenshotWatcher.showsPreview {
        didSet { if persistent, showsPreview != oldValue, showsPreview != ScreenshotWatcher.showsPreview { ScreenshotWatcher.showsPreview = showsPreview } }
    }
    var tools: ToolsConfig {
        didSet { if tools != oldValue { save(); onToolsChange() } }
    }
    /// Yeni kısayol seçilirken var olanlar çalışmasın.
    @ObservationIgnored let recorder = ShortcutRecorder()
    @ObservationIgnored var onToolsChange: () -> Void = {}
    @ObservationIgnored var clipboardCount: () -> Int = { 0 }
    @ObservationIgnored var clearClipboard: () -> Void = {}
    /// Dosya seçme penceresi açıkken ayar paneli kapanmasın.
    @ObservationIgnored var isPicking = false

    @ObservationIgnored var onConfigChange: () -> Void = {}
    @ObservationIgnored private let persistent: Bool
    private static let key = "config"
    private static let toolsKey = "tools"

    init(persistent: Bool = true) {
        self.persistent = persistent
        func stored<T: Decodable>(_ key: String) -> T? {
            guard persistent else { return nil }
            return UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
        }
        config = stored(Self.key) ?? PanelConfig()
        tools = stored(Self.toolsKey) ?? ToolsConfig()
    }

    private func save() {
        guard persistent else { return }
        UserDefaults.standard.set(try? JSONEncoder().encode(config), forKey: Self.key)
        UserDefaults.standard.set(try? JSONEncoder().encode(tools), forKey: Self.toolsKey)
    }

    var needsPermission: Bool {
        permission != .granted && (config.activeActions + tools.hotkeys.filter(\.isReady).map(\.action)).contains { $0.kind.needsLoginWindow }
    }

    func refreshLevels() {
        for dial in Dial.allCases {
            let value = Levels.read(dial)
            if levels[dial] != value { levels[dial] = value }
        }
        if muted != Audio.muted { muted = Audio.muted }
    }

    func adjust(_ dial: Dial, by delta: Double) {
        guard let old = levels[dial] else { return }
        let new = min(1, max(0, old + delta))
        guard new != old else { return }
        levels[dial] = new
        Levels.write(dial, new)
        if dial == .volume, muted, new > 0 {
            Audio.muted = false
            muted = false
        }
    }
}
