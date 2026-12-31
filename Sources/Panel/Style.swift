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
        case .brightness: t("Ekran parlaklığı", "Screen brightness")
        case .volume: t("Ses", "Volume")
        case .keyboardLight: t("Klavye ışığı", "Keyboard light")
        case .seek: t("İleri / geri sar", "Rewind / forward")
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
        case .left: t("Sol şerit", "Left edge")
        case .right: t("Sağ şerit", "Right edge")
        case .top: t("Üst şerit", "Top edge")
        case .bottom: t("Alt şerit", "Bottom edge")
        }
    }

    func title(_ direction: Direction) -> String {
        switch (isVertical, direction) {
        case (true, .forward): t("Yukarı kaydırınca", "Swipe up")
        case (true, .backward): t("Aşağı kaydırınca", "Swipe down")
        case (false, .forward): t("Sağa kaydırınca", "Swipe right")
        case (false, .backward): t("Sola kaydırınca", "Swipe left")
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

extension Corner {
    var title: String {
        switch self {
        case .topLeft: t("Sol üst köşe", "Top-left corner")
        case .topRight: t("Sağ üst köşe", "Top-right corner")
        case .bottomLeft: t("Sol alt köşe", "Bottom-left corner")
        case .bottomRight: t("Sağ alt köşe", "Bottom-right corner")
        }
    }

    var symbol: String {
        switch self {
        case .topLeft: "arrow.up.left"
        case .topRight: "arrow.up.right"
        case .bottomLeft: "arrow.down.left"
        case .bottomRight: "arrow.down.right"
        }
    }

    var isLeft: Bool { self == .topLeft || self == .bottomLeft }
}

extension Trigger {
    /// Göstergedeki çubuk parmağın gittiği yöne, köşede ise o köşeden dolar.
    var fillsFromLeading: Bool {
        switch self {
        case .swipe(_, let direction): direction == .forward
        case .hold(let corner): corner.isLeft
        }
    }
}

extension ActionKind {
    static var groups: [(title: String, kinds: [ActionKind])] { [
        (t("Aç", "Open"), [.openApp, .openURL, .openFile, .runShortcut]),
        ("Panel", [.searchBar, .clipboardHistory]),
        (t("Kapat", "Quit"), [.quitApp, .quitFrontApp, .quitAllApps]),
        (t("Ses ve müzik", "Sound and music"), [.playPause, .nextTrack, .previousTrack, .muteOutput, .muteMic, .setVolume]),
        (t("Ekran", "Display"), [.setBrightness, .darkMode, .nightShift, .trueTone, .screenSaver, .displaySleep]),
        ("Mac", [.lockScreen, .screenshot, .missionControl, .showDesktop, .keepAwake, .sleep, .restart, .shutDown]),
    ] }

    /// Seçim listesindeki ad.
    var title: String {
        switch self {
        case .none: t("Hiçbir şey yapma", "Do nothing")
        case .openApp: t("Uygulama aç", "Open app")
        case .openURL: t("Web sitesi aç", "Open website")
        case .openFile: t("Dosya veya klasör aç", "Open file or folder")
        case .runShortcut: t("Kestirme çalıştır", "Run shortcut")
        case .quitApp: t("Uygulama kapat", "Quit app")
        case .quitFrontApp: t("Öndeki uygulamayı kapat", "Quit front app")
        case .quitAllApps: t("Tüm uygulamaları kapat", "Quit all apps")
        case .playPause: t("Oynat / duraklat", "Play / pause")
        case .nextTrack: t("Sonraki parça", "Next track")
        case .previousTrack: t("Önceki parça", "Previous track")
        case .muteOutput: t("Sesi aç / kapat", "Mute / unmute sound")
        case .muteMic: t("Mikrofonu aç / kapat", "Mute / unmute mic")
        case .setVolume: t("Sesi bir değere getir", "Set volume to a level")
        case .setBrightness: t("Parlaklığı bir değere getir", "Set brightness to a level")
        case .darkMode: t("Koyu / açık görünüm", "Dark / light mode")
        case .nightShift: t("Night Shift aç / kapat", "Night Shift on / off")
        case .trueTone: t("True Tone aç / kapat", "True Tone on / off")
        case .screenSaver: t("Ekran koruyucu", "Screen saver")
        case .displaySleep: t("Ekranı kapat", "Turn off display")
        case .searchBar: t("Arama çubuğunu aç", "Open search bar")
        case .clipboardHistory: t("Son kopyalananları göster", "Show clipboard history")
        case .lockScreen: t("Mac'i kilitle", "Lock Mac")
        case .screenshot: t("Ekran görüntüsü al", "Take screenshot")
        case .missionControl: "Mission Control"
        case .showDesktop: t("Masaüstünü göster", "Show desktop")
        case .keepAwake: t("Uyanık tut / bırak", "Keep awake on / off")
        case .sleep: t("Mac'i uyut", "Put Mac to sleep")
        case .restart: t("Mac'i yeniden başlat", "Restart Mac")
        case .shutDown: t("Mac'i kapat", "Shut down Mac")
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
        case .searchBar: "magnifyingglass"
        case .clipboardHistory: "list.clipboard.fill"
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
        guard isReady || kind == .none else { return t("\(kind.title): seçilmedi", "\(kind.title): not chosen") }
        let name = targetName ?? "", level = percent(amount ?? Self.defaultAmount)
        switch kind {
        case .openApp, .openURL, .openFile: return t("\(name) aç", "Open \(name)")
        case .quitApp: return t("\(name) kapat", "Quit \(name)")
        case .runShortcut: return targetName ?? kind.title
        case .setVolume: return t("Sesi \(level) yap", "Volume to \(level)")
        case .setBrightness: return t("Parlaklığı \(level) yap", "Brightness to \(level)")
        case .none: return t("Boş", "Empty")
        default: return kind.title
        }
    }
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
