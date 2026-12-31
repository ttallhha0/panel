import AppKit
import Bridge
import Observation
import PanelCore

@MainActor
@Observable
final class AppModel {
    var config: PanelConfig {
        didSet { if config != oldValue { save(); onConfigChange() } }
    }
    private(set) var levels: [Level: Double] = [:]
    private(set) var muted = false
    /// Ayar paneli açıkken trackpad üzerindeki parmaklar.
    var contacts: [Contact] = []
    var shutDownPermission = ShutDown.permission

    @ObservationIgnored var onConfigChange: () -> Void = {}
    @ObservationIgnored private let persistent: Bool
    private static let key = "config"

    init(persistent: Bool = true) {
        self.persistent = persistent
        let stored = persistent ? UserDefaults.standard.data(forKey: Self.key) : nil
        config = stored.flatMap { try? JSONDecoder().decode(PanelConfig.self, from: $0) } ?? PanelConfig()
    }

    private func save() {
        guard persistent else { return }
        UserDefaults.standard.set(try? JSONEncoder().encode(config), forKey: Self.key)
    }

    // MARK: - Seviyeler

    func refreshLevels() {
        for level in Level.allCases {
            let value = read(level)
            if levels[level] != value { levels[level] = value }
        }
        if muted != Audio.muted { muted = Audio.muted }
    }

    func adjust(_ level: Level, by delta: Double) {
        guard let old = levels[level] else { return }
        let new = min(1, max(0, old + delta))
        guard new != old else { return }
        levels[level] = new
        switch level {
        case .brightness:
            _ = PBBrightnessSet(Self.display, Float(new))
        case .volume:
            Audio.volume = Float(new)
            if muted, new > 0 {
                Audio.muted = false
                muted = false
            }
        }
    }

    private func read(_ level: Level) -> Double? {
        switch level {
        case .brightness:
            var value: Float = 0
            return PBBrightnessGet(Self.display, &value) ? Double(value) : nil
        case .volume:
            return Audio.volume.map(Double.init)
        }
    }

    private static var display: CGDirectDisplayID {
        var ids = [CGDirectDisplayID](repeating: 0, count: 8)
        var count: UInt32 = 0
        CGGetOnlineDisplayList(8, &ids, &count)
        return ids.prefix(Int(count)).first { CGDisplayIsBuiltin($0) != 0 } ?? CGMainDisplayID()
    }
}
