import PanelCore
import SwiftUI

enum Palette {
    static let base = Color(hex: 0x17181A)
    static let light = Color(hex: 0xFFF1D8)
    static let sound = Color(hex: 0xCFD5DD)
    static let quit = Color(hex: 0xF2F3F5)
    static let shutDown = Color(hex: 0xFF6B5E)
}

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255
        )
    }
}

extension Level {
    var tint: Color { self == .brightness ? Palette.light : Palette.sound }

    func symbol(_ value: Double, muted: Bool) -> String {
        switch self {
        case .brightness: value < 0.5 ? "sun.min.fill" : "sun.max.fill"
        case .volume:
            if muted || value == 0 { "speaker.slash.fill" }
            else if value < 0.34 { "speaker.wave.1.fill" }
            else if value < 0.67 { "speaker.wave.2.fill" }
            else { "speaker.wave.3.fill" }
        }
    }
}

extension SwipeAction {
    var title: String { self == .quitApps ? "Uygulamaları kapat" : "Mac'i kapat" }
    var armedTitle: String { self == .quitApps ? "Bırakınca uygulamalar kapanır" : "Bırakınca Mac kapanır" }
    var tint: Color { self == .quitApps ? Palette.quit : Palette.shutDown }
    var symbol: String { self == .quitApps ? "xmark.square.fill" : "power" }
}
