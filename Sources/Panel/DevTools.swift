#if DEBUG
import AppKit
import PanelCore
import SwiftUI

/// Yalnızca geliştirme derlemesinde:
///   --live <klasör>     hareketleri ve ekranları sentetik parmaklarla sürer; işler gerçekten çalışmaz
///   --seek <klasör>     10 dakikalık test dosyası çalarken sarmayı dener; başka medyaya dokunmaz
///   --action <iş> [hedef]   tek bir işi gerçekten çalıştırır
@MainActor
enum DevTools {
    static func run(_ arguments: [String]) -> Bool {
        guard arguments.count > 2 else { return false }
        switch arguments[1] {
        case "--live": live(to: arguments[2])
        case "--seek": seek(to: arguments[2])
        case "--action":
            guard let kind = ActionKind(rawValue: arguments[2]) else { return false }
            let extra = arguments.count > 3 ? arguments[3] : nil
            print(kind.rawValue, "→", Actions.perform(ActionConfig(kind, target: extra, amount: extra.flatMap(Double.init))))
            spin(1.2)
        default: return false
        }
        return true
    }

    private static func spin(_ seconds: Double) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }

    private static func seek(to folder: String) {
        let coordinator = Coordinator(model: AppModel(persistent: false))
        coordinator.perform = { _ in .done(nil) }
        coordinator.start()
        TrackpadReader.shared.stop()
        func position() -> String {
            var result = "?"
            var done = false
            Task { result = "\(await NowPlaying.read())"; done = true }
            while !done { spin(0.02) }
            return result
        }
        func slide(_ from: Double, _ to: Double, frame: Double = 0.01) {
            guard position().hasSuffix("duration: 600.0)") else { print("test dosyası çalmıyor, durduruldu"); exit(1) }
            for i in 0...30 {
                coordinator.receive([Contact(id: 1, position: CGPoint(x: from + (to - from) * Double(i) / 30, y: 0.03))])
                spin(frame)
            }
        }
        spin(0.5)
        print("başta:", position())
        slide(0.2, 0.8)
        spin(0.15)
        capture("\(folder)/hud-sar.png")
        spin(0.4)
        print("parmak durunca:", position())
        for i in 0...20 {
            coordinator.receive([Contact(id: 1, position: CGPoint(x: 0.8, y: 0.03 + 0.02 * Double(i)))])
            spin(0.01)
        }
        coordinator.receive([])
        spin(0.5)
        print("aşağı çekip vazgeçince:", position())
        spin(1)
        slide(0.3, 0.6, frame: 0.0005)
        coordinator.receive([])
        spin(0.6)
        print("çok hızlı kaydırınca:", position())
        coordinator.stop()
    }

    private static func live(to folder: String) {
        let model = AppModel(persistent: false)
        let coordinator = Coordinator(model: model)
        var performed: [String] = []
        coordinator.perform = { performed.append($0.title); return .done("Yapıldı: \($0.title)") }
        coordinator.readMedia = { .nothing }
        coordinator.start()
        TrackpadReader.shared.stop()

        func touch(_ x: Double, _ y: Double) {
            coordinator.receive([Contact(id: 1, position: CGPoint(x: x, y: y))])
            spin(0.008)
        }
        func slide(_ a: (Double, Double), _ b: (Double, Double)) {
            for i in 0...30 {
                let t = Double(i) / 30
                touch(a.0 + (b.0 - a.0) * t, a.1 + (b.1 - a.1) * t)
            }
        }
        func circle(clockwise: Bool, laps: Double = 1) {
            for i in 0...50 {
                let angle = -Double.pi * 0.75 + (clockwise ? 1 : -1) * Double(i) / 50 * laps * 2 * .pi
                touch(0.18 + 0.15 * cos(angle), 0.27 + 0.23 * sin(angle))
            }
        }
        func lift() { coordinator.receive([]) }

        spin(0.5) // Açılışta yazılmış bir tuş hareketleri engellemesin.
        let before = model.levels
        for (name, x) in [("parlaklik", 0.02), ("ses", 0.98)] {
            let origin = CursorLock.location
            slide((x, 0.6), (x, 0.5))
            CGWarpMouseCursorPosition(CGPoint(x: origin.x + 50, y: origin.y))
            slide((x, 0.5), (x, 0.45))
            spin(0.35)
            let now = CursorLock.location
            print(name, "imleç sapması:", hypot(now.x - origin.x, now.y - origin.y))
            capture("\(folder)/hud-\(name).png")
            slide((x, 0.45), (x, 0.6))
            lift()
        }
        for (dial, value) in before { Levels.write(dial, value) }
        model.refreshLevels()
        print("seviyeler geri geldi:", before.allSatisfy { abs($0.value - (model.levels[$0.key] ?? -1)) < 0.02 })
        spin(1.3)

        slide((0.08, 0.97), (0.5, 0.97)); spin(0.35); capture("\(folder)/hud-kapat.png"); slide((0.5, 0.97), (0.9, 0.97)); lift(); spin(2)
        slide((0.92, 0.97), (0.1, 0.97)); spin(0.2); capture("\(folder)/hud-mac.png"); lift(); spin(2)
        circle(clockwise: true, laps: 0.7); spin(0.35); capture("\(folder)/hud-daire.png"); lift(); spin(0.8)
        print("yarım daire dahil çalışanlar:", performed)
        circle(clockwise: true); lift(); spin(2)
        circle(clockwise: false); lift(); spin(2)
        slide((0.3, 0.03), (0.7, 0.03)); spin(0.35); capture("\(folder)/hud-yok.png"); lift(); spin(1.6)
        slide((0.92, 0.97), (0.1, 0.97)); coordinator.lost(); spin(0.8)
        print("hepsi:", performed)

        model.permission = .granted // Belgelerdeki görüntüde izin notu olmasın.
        shoot(model, nil, "\(folder)/ayarlar.png")
        model.config[.clockwise] = ActionConfig(.openURL, target: "youtube.com")
        model.config[.counterclockwise] = ActionConfig(.openApp, target: "/System/Applications/Music.app")
        shoot(model, .circle, "\(folder)/ayarlar-daire.png")
        model.config[.left] = StripConfig(mode: .actions, dial: .volume, forward: .init(.openURL, target: "youtube.com"), backward: .init(.quitFrontApp))
        model.config[.right].dial = .keyboardLight
        model.config[.top] = StripConfig(mode: .actions, dial: .seek, forward: .init(.nextTrack), backward: .init(.previousTrack))
        model.config[.clockwise] = ActionConfig(.openApp, target: "/System/Applications/Calculator.app")
        model.config[.counterclockwise] = ActionConfig(.setVolume, amount: 0.3)
        model.config[.bottom].backward = ActionConfig(.runShortcut)
        shoot(model, nil, "\(folder)/ozel-liste.png")
        shoot(model, .circle, "\(folder)/ozel-daire.png")
        shoot(model, .strip(.left), "\(folder)/ozel-sol.png")
        shoot(model, .strip(.bottom), "\(folder)/ozel-alt.png")
        shoot(model, .strip(.right), "\(folder)/ozel-sag.png")
        slide((0.02, 0.85), (0.02, 0.15)); lift(); spin(0.2)
        print("özelleştirilmiş sol şerit:", performed.last ?? "-")
        circle(clockwise: true); spin(0.3); capture("\(folder)/hud-ozel.png"); lift(); spin(0.2)
        print("özelleştirilmiş daire:", performed.last ?? "-")
        spin(1.9)
        print("açık kalan pencere:", NSApp.windows.filter(\.isVisible).count)
        coordinator.stop()
    }

    private static func shoot(_ model: AppModel, _ page: Gesture?, _ path: String) {
        let window = NSWindow(contentViewController: NSHostingController(rootView: ControlsView(model: model, open: page)))
        window.title = "Panel"
        window.isReleasedWhenClosed = false
        window.center()
        window.orderFrontRegardless()
        spin(0.5)
        capture(path)
        window.close()
    }

    private static func capture(_ path: String) {
        typealias Create = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
        guard let window = NSApp.windows.first(where: \.isVisible),
              let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage"),
              let image = unsafeBitCast(symbol, to: Create.self)(.null, 1 << 3, UInt32(window.windowNumber), 1)
        else { return print("yakalanamadı:", path) }
        let bitmap = NSBitmapImageRep(cgImage: image.takeRetainedValue())
        try? bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }
}
#endif
