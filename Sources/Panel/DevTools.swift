#if DEBUG
import AppKit
import PanelCore
import SwiftUI

/// Yalnızca geliştirme derlemesinde: `swift run Panel --live <klasör>`.
/// Gerçek pencereleri sentetik parmaklarla sürer ve yalnızca kendi pencerelerini yakalar.
/// Alt şerit eylemleri burada hiçbir zaman gerçekten çalışmaz.
@MainActor
enum DevTools {
    static func run(_ arguments: [String]) -> Bool {
        guard arguments.count > 2, arguments[1] == "--live" else { return false }
        live(to: arguments[2])
        return true
    }

    private static func live(to folder: String) {
        let coordinator = Coordinator()
        var performed: [SwipeAction] = []
        coordinator.perform = { performed.append($0); return $0 == .quitApps ? "7 uygulama kapatılıyor" : "Mac kapanıyor" }
        coordinator.start()
        TrackpadReader.shared.stop()

        func spin(_ seconds: Double) { RunLoop.main.run(until: Date().addingTimeInterval(seconds)) }
        func slide(_ a: (Double, Double), _ b: (Double, Double)) {
            for i in 0...30 {
                let t = Double(i) / 30
                coordinator.receive([Contact(id: 1, position: CGPoint(x: a.0 + (b.0 - a.0) * t, y: a.1 + (b.1 - a.1) * t))])
                spin(0.008)
            }
        }
        func lift() { coordinator.receive([]) }

        spin(0.5) // Açılışta yazılmış bir tuş hareketleri engellemesin.
        let before = coordinator.model.levels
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
        for (level, value) in before {
            coordinator.model.refreshLevels()
            coordinator.model.adjust(level, by: value - (coordinator.model.levels[level] ?? value))
        }
        coordinator.model.refreshLevels()
        print("önce:", before, "\nsonra:", coordinator.model.levels)
        spin(1.3)

        for (name, from, to) in [("kapat", 0.08, 0.5), ("mac", 0.92, 0.5)] {
            slide((from, 0.97), (to, 0.97))
            spin(0.35)
            capture("\(folder)/hud-\(name)-yarim.png")
            slide((to, 0.97), (from < 0.5 ? 0.9 : 0.1, 0.97))
            spin(0.1)
            capture("\(folder)/hud-\(name)-dolu.png")
            print(name, "parmak kalkmadan:", performed.map(\.rawValue))
            lift()
            spin(0.1)
            print(name, "kalkınca:", performed.map(\.rawValue))
            spin(2.2)
        }
        slide((0.92, 0.97), (0.1, 0.97))
        coordinator.lost()
        spin(0.8)
        print("bağlantı kopunca:", performed.count == 2 ? "çalışmadı (doğru)" : "HATA")
        print("açık kalan pencere:", NSApp.windows.filter(\.isVisible).count)

        coordinator.controlsVisible = true
        coordinator.model.contacts = [Contact(id: 1, position: CGPoint(x: 0.03, y: 0.45)), Contact(id: 2, position: CGPoint(x: 0.6, y: 0.5))]
        let window = NSWindow(contentViewController: NSHostingController(rootView: ControlsView(model: coordinator.model)))
        window.title = "Panel"
        window.isReleasedWhenClosed = false
        window.center()
        window.orderFrontRegardless()
        spin(0.6)
        capture("\(folder)/ayarlar.png")
        window.close()
        coordinator.stop()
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
