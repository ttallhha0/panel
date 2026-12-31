import AppKit
import PanelCore
import SwiftUI

enum Palette {
    static let base = Color(hex: 0x17181A)
    static let light = Color(hex: 0xFFF1D8)
    static let sound = Color(hex: 0xCFD5DD)
    static let action = Color(hex: 0xF2F3F5)
    static let power = Color(hex: 0xFF6B5E)
}

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255
        )
    }
}

extension Dial {
    var title: String {
        switch self {
        case .brightness: "Ekran parlaklığı"
        case .volume: "Ses"
        case .keyboardLight: "Klavye ışığı"
        case .seek: "İleri / geri sar"
        }
    }

    var symbol: String { symbol(1, muted: false) }

    func symbol(_ value: Double, muted: Bool) -> String {
        switch self {
        case .brightness: value < 0.5 ? "sun.min.fill" : "sun.max.fill"
        case .volume:
            if muted || value == 0 { "speaker.slash.fill" }
            else if value < 0.34 { "speaker.wave.1.fill" }
            else if value < 0.67 { "speaker.wave.2.fill" }
            else { "speaker.wave.3.fill" }
        case .keyboardLight: value == 0 ? "light.min" : "light.max"
        case .seek: "forward.fill"
        }
    }

    var tint: Color { self == .volume ? Palette.sound : Palette.light }
}

extension Strip {
    var title: String {
        switch self {
        case .left: "Sol şerit"
        case .right: "Sağ şerit"
        case .top: "Üst şerit"
        case .bottom: "Alt şerit"
        }
    }

    func title(_ direction: Direction) -> String {
        switch (isVertical, direction) {
        case (true, .forward): "Yukarı kaydırınca"
        case (true, .backward): "Aşağı kaydırınca"
        case (false, .forward): "Sağa kaydırınca"
        case (false, .backward): "Sola kaydırınca"
        }
    }

    func arrow(_ direction: Direction) -> String {
        switch (isVertical, direction) {
        case (true, .forward): "arrow.up"
        case (true, .backward): "arrow.down"
        case (false, .forward): "arrow.right"
        case (false, .backward): "arrow.left"
        }
    }
}

extension Turn {
    var title: String { self == .clockwise ? "Saat yönünde" : "Saat yönünün tersine" }
    var symbol: String { self == .clockwise ? "arrow.clockwise" : "arrow.counterclockwise" }
}

extension Trigger {
    /// Göstergedeki çubuk parmağın gittiği yöne dolar.
    var fillsFromLeading: Bool {
        switch self {
        case .swipe(_, let direction): direction == .forward
        case .circle(let turn): turn == .clockwise
        }
    }
}

extension ActionKind {
    static let groups: [(title: String, kinds: [ActionKind])] = [
        ("Aç", [.openApp, .openURL, .openFile, .runShortcut]),
        ("Kapat", [.quitApp, .quitFrontApp, .quitAllApps]),
        ("Ses ve müzik", [.playPause, .nextTrack, .previousTrack, .muteOutput, .muteMic, .setVolume]),
        ("Ekran", [.setBrightness, .darkMode, .nightShift, .trueTone, .screenSaver, .displaySleep]),
        ("Mac", [.lockScreen, .screenshot, .missionControl, .showDesktop, .keepAwake, .sleep, .restart, .shutDown]),
    ]

    /// Seçim listesindeki ad.
    var title: String {
        switch self {
        case .none: "Hiçbir şey yapma"
        case .openApp: "Uygulama aç"
        case .openURL: "Web sitesi aç"
        case .openFile: "Dosya veya klasör aç"
        case .runShortcut: "Kestirme çalıştır"
        case .quitApp: "Uygulama kapat"
        case .quitFrontApp: "Öndeki uygulamayı kapat"
        case .quitAllApps: "Tüm uygulamaları kapat"
        case .playPause: "Oynat / duraklat"
        case .nextTrack: "Sonraki parça"
        case .previousTrack: "Önceki parça"
        case .muteOutput: "Sesi aç / kapat"
        case .muteMic: "Mikrofonu aç / kapat"
        case .setVolume: "Sesi bir değere getir"
        case .setBrightness: "Parlaklığı bir değere getir"
        case .darkMode: "Koyu / açık görünüm"
        case .nightShift: "Night Shift aç / kapat"
        case .trueTone: "True Tone aç / kapat"
        case .screenSaver: "Ekran koruyucu"
        case .displaySleep: "Ekranı kapat"
        case .lockScreen: "Mac'i kilitle"
        case .screenshot: "Ekran görüntüsü al"
        case .missionControl: "Mission Control"
        case .showDesktop: "Masaüstünü göster"
        case .keepAwake: "Uyanık tut / bırak"
        case .sleep: "Mac'i uyut"
        case .restart: "Mac'i yeniden başlat"
        case .shutDown: "Mac'i kapat"
        }
    }

    var symbol: String {
        switch self {
        case .none: "circle.dashed"
        case .openApp: "app.fill"
        case .openURL: "globe"
        case .openFile: "folder.fill"
        case .runShortcut: "bolt.fill"
        case .quitApp: "xmark.app.fill"
        case .quitFrontApp: "macwindow"
        case .quitAllApps: "xmark.square.fill"
        case .playPause: "playpause.fill"
        case .nextTrack: "forward.end.fill"
        case .previousTrack: "backward.end.fill"
        case .muteOutput: "speaker.slash.fill"
        case .muteMic: "mic.slash.fill"
        case .setVolume: "speaker.wave.2.fill"
        case .setBrightness: "sun.max.fill"
        case .darkMode: "circle.lefthalf.filled"
        case .nightShift: "sunset.fill"
        case .trueTone: "sun.dust.fill"
        case .screenSaver: "sparkles.tv.fill"
        case .displaySleep: "display"
        case .lockScreen: "lock.fill"
        case .screenshot: "camera.viewfinder"
        case .missionControl: "rectangle.3.group.fill"
        case .showDesktop: "menubar.dock.rectangle"
        case .keepAwake: "cup.and.saucer.fill"
        case .sleep: "moon.fill"
        case .restart: "restart"
        case .shutDown: "power"
        }
    }

    var needsLoginWindow: Bool { self == .shutDown || self == .restart }
    var tint: Color { needsLoginWindow ? Palette.power : Palette.action }
}

extension ActionConfig {
    static let defaultAmount = 0.5

    /// Seçilen uygulamanın, sitenin ya da kestirmenin okunur adı.
    var targetName: String? {
        switch kind.need {
        case .app: target.map(InstalledApp.name)
        case .file: target.map { FileManager.default.displayName(atPath: $0) }
        case .url: url.map { ($0.host ?? $0.absoluteString).replacingOccurrences(of: "www.", with: "") }
        case .shortcut: target
        case .nothing, .amount: nil
        }
    }

    /// Haritada ve göstergede görünen kısa cümle.
    var title: String {
        guard isReady || kind == .none else { return "\(kind.title): seçilmedi" }
        switch kind {
        case .openApp, .openURL, .openFile: return "\(targetName ?? "") aç"
        case .quitApp: return "\(targetName ?? "") kapat"
        case .runShortcut: return targetName ?? kind.title
        case .setVolume: return "Sesi %\(percent) yap"
        case .setBrightness: return "Parlaklığı %\(percent) yap"
        case .none: return "Boş"
        default: return kind.title
        }
    }

    private var percent: Int { Int(((amount ?? Self.defaultAmount) * 100).rounded()) }
}

/// İşin simgesi; uygulamalar kendi simgeleriyle görünür.
struct ActionIcon: View {
    let action: ActionConfig
    var size: CGFloat = 16

    var body: some View {
        if action.kind.need == .app, let path = action.target, FileManager.default.fileExists(atPath: path) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: path)).resizable().frame(width: size * 1.35, height: size * 1.35)
        } else {
            Image(systemName: action.kind.symbol).font(.system(size: size, weight: .semibold))
        }
    }
}
