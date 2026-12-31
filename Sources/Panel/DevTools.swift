#if DEBUG
import AppKit
import IOKit.pwr_mgt
import PanelCore
import SwiftUI

/// Yalnızca geliştirme derlemesinde:
///   --live <klasör>     hareketleri ve ekranları sentetik parmaklarla sürer; işler gerçekten çalışmaz
///   --seek <klasör>     10 dakikalık test dosyası çalarken sarmayı dener; başka medyaya dokunmaz
///   --tools <klasör>    kopyalama geçmişini, ekran görüntüsünü ve aramayı ayrı pano ve klasörlerle dener
///   --system -          gerçek kısayol, doğrudan yapıştırma ve gerçek ekran görüntüsü; dosyasını geri siler
///   --power -           6 sn imleç gezdirir, sonra 4 kez göstergeyi açar; tüketimi ölçmek için
///   --action <iş> [hedef]   tek bir işi gerçekten çalıştırır
@MainActor
enum DevTools {
    static func run(_ arguments: [String]) -> Bool {
        guard arguments.count > 2 else { return false }
        switch arguments[1] {
        case "--live": live(to: arguments[2])
        case "--seek": seek(to: arguments[2])
        case "--power": power()
        case "--tools": tools(to: arguments[2])
        case "--system": system()
        case "--action":
            guard let kind = ActionKind(rawValue: arguments[2]) else { return false }
            let extra = arguments.count > 3 ? arguments[3] : nil
            print(kind.rawValue, "→", Actions.perform(ActionConfig(kind, target: extra, amount: extra.flatMap(Double.init))))
            spin(1.2)
        case "--once": once(log: arguments[2])
        default: return false
        }
        return true
    }

    /// Fotoğrafı gerçek panoya koyar; yapıştırmayı başka bir uygulama dener. Komutlar log'un yanındaki "komut" dosyasından gelir.
    private static func once(log: String) {
        FileManager.default.createFile(atPath: log, contents: nil)
        let out = FileHandle(forWritingAtPath: log)!, command = (log as NSString).deletingLastPathComponent + "/komut"
        func say(_ text: String) { out.write(Data((text + "\n").utf8)) }
        let root = FileManager.default.temporaryDirectory.appending(path: "panel-once-\(UUID().uuidString)")
        let store = ClipboardStore(folder: root)
        store.start()
        say("izin: \(AXIsProcessTrusted()) \(CGPreflightListenEventAccess())")
        let end = Date().addingTimeInterval(50)
        var was = false
        NSApplication.shared.finishLaunching()
        while Date() < end {
            if let event = NSApp.nextEvent(matching: .any, until: Date().addingTimeInterval(0.02), inMode: .default, dequeue: true) { NSApp.sendEvent(event) }
            if store.photo.isOnBoard != was { was.toggle(); say(was ? "panoda" : "kalktı, liste \(store.history.entries.count)") }
            guard let text = try? String(contentsOfFile: command, encoding: .utf8) else { continue }
            try? FileManager.default.removeItem(atPath: command)
            say("komut \(text)")
            switch text {
            case "liste": if let entry = store.history.entries.first { _ = store.restore(entry) }
            case "bitir": store.photo.leave(); store.flush(); try? FileManager.default.removeItem(at: root); return
            default: if let png = FileManager.default.contents(atPath: text) { store.add(screenshot: png) }
            }
        }
        try? FileManager.default.removeItem(at: root)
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

    private static func power() {
        let coordinator = Coordinator(model: AppModel(persistent: false))
        coordinator.perform = { _ in .done(nil) }
        coordinator.start()
        TrackpadReader.shared.stop()
        func drive(_ y: Double, _ seconds: Double) async {
            let start = CACurrentMediaTime()
            while CACurrentMediaTime() - start < seconds {
                let t = (CACurrentMediaTime() - start) / 2
                let x = 0.1 + 0.8 * abs(2 * (t - t.rounded(.down)) - 1)
                coordinator.receive([Contact(id: 1, position: CGPoint(x: 1 - x, y: y))])
                try? await Task.sleep(for: .milliseconds(10))
            }
            coordinator.receive([])
        }
        // Gerçek uygulama döngüsü: nested döngüde animasyonlar farklı davranır.
        Task {
            await drive(0.5, 6)
            for _ in 0..<4 {
                await drive(0.97, 1)
                try? await Task.sleep(for: .seconds(2))
            }
            exit(0)
        }
        NSApp.run()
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
        func hold(_ x: Double, _ y: Double, _ seconds: Double) {
            let end = CACurrentMediaTime() + seconds
            while CACurrentMediaTime() < end { touch(x, y) }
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
        model.config.holdTime = 1.2
        hold(0.04, 0.06, 0.85); capture("\(folder)/hud-kose.png"); lift(); spin(0.8)
        print("erken kaldırılan köşe dahil çalışanlar:", performed)
        model.config.holdTime = 0.5
        hold(0.04, 0.06, 0.7); print("parmak kalkmadan:", performed.last ?? "-"); hold(0.04, 0.06, 1); lift(); spin(2)
        hold(0.96, 0.06, 0.7); lift(); spin(2)
        hold(0.04, 0.94, 1); lift(); spin(0.5) // boş köşe
        slide((0.3, 0.03), (0.7, 0.03)); spin(0.35); capture("\(folder)/hud-yok.png"); lift(); spin(1.6)
        slide((0.92, 0.97), (0.1, 0.97)); coordinator.lost(); spin(0.8)
        print("hepsi:", performed)

        model.permission = .granted // Belgelerdeki görüntüde izin notu olmasın.
        shoot(model, nil, "\(folder)/ayarlar.png")
        model.config[.topLeft] = ActionConfig(.openURL, target: "youtube.com")
        model.config[.topRight] = ActionConfig(.openApp, target: "/System/Applications/Music.app")
        model.config[.bottomRight] = ActionConfig(.playPause)
        shoot(model, .corners, "\(folder)/ayarlar-kose.png")
        model.config[.left] = StripConfig(mode: .actions, dial: .volume, forward: .init(.openURL, target: "youtube.com"), backward: .init(.quitFrontApp))
        model.config[.right].dial = .keyboardLight
        model.config[.top] = StripConfig(mode: .actions, dial: .seek, forward: .init(.nextTrack), backward: .init(.previousTrack))
        model.config[.topLeft] = ActionConfig(.openApp, target: "/System/Applications/Calculator.app")
        model.config[.topRight] = ActionConfig(.setVolume, amount: 0.3)
        model.config[.bottomLeft] = ActionConfig(.shutDown)
        model.config[.bottom].backward = ActionConfig(.runShortcut)
        shoot(model, nil, "\(folder)/ozel-liste.png")
        shoot(model, .corners, "\(folder)/ozel-kose.png")
        shoot(model, .strip(.left), "\(folder)/ozel-sol.png")
        shoot(model, .strip(.bottom), "\(folder)/ozel-alt.png")
        shoot(model, .strip(.right), "\(folder)/ozel-sag.png")
        slide((0.02, 0.85), (0.02, 0.15)); lift(); spin(0.2)
        print("özelleştirilmiş sol şerit:", performed.last ?? "-")
        hold(0.04, 0.06, 0.45); capture("\(folder)/hud-ozel.png"); hold(0.04, 0.06, 0.2); lift(); spin(0.2)
        print("özelleştirilmiş köşe:", performed.last ?? "-")
        hold(0.04, 0.94, 1.2); print("kapatma 1,2 sn'de:", performed.last ?? "-"); hold(0.04, 0.94, 0.5); lift()
        print("kapatma 1,7 sn'de:", performed.last ?? "-")
        spin(1.9)
        print("açık kalan pencere:", NSApp.windows.filter(\.isVisible).count)
        coordinator.stop()
    }

    private final class PasteCounter: NSTextView {
        var count = 0
        override func paste(_ sender: Any?) { count += 1 }
        // Gerçek panoda ne olduğuna bakmadan ⌘V'yi kabul et; içerik okunmaz.
        override func validateUserInterfaceItem(_ item: NSValidatedUserInterfaceItem) -> Bool { true }
    }

    /// Klavye kısayolları yalnızca uygulamanın olay döngüsünde dağıtılır.
    private static func pump(_ seconds: Double) {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            if let event = NSApp.nextEvent(matching: .any, until: end, inMode: .default, dequeue: true) { NSApp.sendEvent(event) }
        }
    }

    /// Kullanıcının bağladığı kısayollar, gerçek tuş basışlarıyla. İşler sahte: hiçbir şey gerçekten açılmaz, kapanmaz.
    private static func hotkeys(_ model: AppModel, _ tools: Tools, _ press: (UInt16, CGEventFlags) -> Void, _ check: (String, Bool) -> Void) {
        let coordinator = Coordinator(model: model)
        var performed: [ActionKind] = []
        coordinator.perform = { performed.append($0.kind); return $0.kind == .openURL ? .failed("Adres açılamadı") : .done("Yapıldı") }
        tools.run = coordinator.run
        let flags: CGEventFlags = [.maskControl, .maskAlternate, .maskShift]
        func keys(_ key: UInt16) -> Shortcut { Shortcut(key: key, [.control, .option, .shift]) }
        func messageShown() -> Bool { NSApp.windows.contains { $0.isVisible && $0 is NSPanel } }
        /// Basar, bu basışla çalışan işleri verir.
        func result(_ key: UInt16) -> [ActionKind] { performed = []; press(key, flags); pump(0.25); return performed }

        model.tools.hotkeys = [
            Hotkey(shortcut: keys(40), action: .init(.openApp, target: "/System/Applications/Calculator.app")), Hotkey(shortcut: keys(38), action: .init(.darkMode)),
            Hotkey(shortcut: keys(4), action: .init(.shutDown)), Hotkey(shortcut: keys(5), action: .init(.openURL)), Hotkey(action: .init(.muteMic)),
            Hotkey(shortcut: keys(3), action: .init(.openURL, target: "example.com")),
        ]
        check("kısayol uygulamayı açar, ayrıca yazmaz", result(40) == [.openApp] && !messageShown())
        check("kısayol işi yapar, sonucu yazar", result(38) == [.darkMode] && messageShown())
        check("adresi yazılmamış kısayol çalışmaz", result(5).isEmpty)
        pump(1.8)
        check("olmayan iş söylenir", result(3) == [.openURL] && messageShown())
        check("kapatma ilk basışta sorar", result(4).isEmpty && messageShown())
        check("kapatma ikinci basışta çalışır", result(4) == [.shutDown])
        check("sonraki basış yine sorar", result(4).isEmpty)
        pump(2.6)
        check("geç kalan ikinci basış sayılmaz", result(4).isEmpty)
        model.recorder.start(.hotkey(UUID())) { _ in }
        check("tuş seçerken kısayollar susar", result(40).isEmpty)
        model.recorder.stop()
        check("seçim bitince geri gelir", result(40) == [.openApp])
        model.tools.hotkeys = []
        check("silinen kısayol çalışmaz", result(40).isEmpty)
        pump(1.8)
    }

    private static func system() {
        NSApp.finishLaunching()
        func check(_ name: String, _ passed: Bool) { print(passed ? "✓" : "✗ HATA", name) }
        func press(_ key: UInt16, _ flags: CGEventFlags) {
            for down in [true, false] {
                let event = CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: down)
                event?.flags = flags
                event?.post(tap: .cghidEventTap)
                pump(0.03)
            }
        }
        check("tuş adları", KeyLayout.name(of: 8) == "C" && KeyLayout.key(for: "v") == 9 && Shortcut.commandSpace.title == "⌘ Boşluk")
        check("⇧⌘4 macOS'in", Hotkeys.isUsedBySystem(Shortcut(key: 21, [.command, .shift])))
        if let q = KeyLayout.key(for: "q") {
            check("⇧⌘Q ve ⌃⌘Q macOS'in", Hotkeys.isUsedBySystem(Shortcut(key: q, [.command, .shift])) && Hotkeys.isUsedBySystem(Shortcut(key: q, [.command, .control])))
            check("⌃⌥Q serbest", !Hotkeys.isUsedBySystem(Shortcut(key: q, [.control, .option])))
        }
        print("  ⌘ Boşluk macOS'te açık mı:", Hotkeys.isUsedBySystem(.commandSpace))

        let root = FileManager.default.temporaryDirectory.appending(path: "panel-system-\(UUID().uuidString)")
        let board = NSPasteboard(name: .init("panel.deneme"))
        defer { board.releaseGlobally(); try? FileManager.default.removeItem(at: root) }
        let model = AppModel(persistent: false)
        model.tools.searchShortcut = Shortcut(key: 49, [.control, .option, .shift, .command])
        model.tools.clipboardEnabled = true
        model.tools.pastesDirectly = true
        model.tools.copiesScreenshots = false
        let store = ClipboardStore(folder: root, board: board)
        let tools = Tools(model: model, clipboard: store, screenshots: ScreenshotWatcher())
        tools.start()
        hotkeys(model, tools, press, check)
        press(49, [.maskControl, .maskAlternate, .maskShift, .maskCommand])
        pump(0.3)
        check("kısayol arama çubuğunu açıyor", tools.launcher.isOpen)
        press(49, [.maskControl, .maskAlternate, .maskShift, .maskCommand])
        pump(0.3)
        check("aynı kısayol kapatıyor", !tools.launcher.isOpen)

        // Doğrudan yapıştırma: ⌘V yalnızca bu pencere öndeyse gönderilir.
        let text = PasteCounter(frame: NSRect(x: 0, y: 0, width: 300, height: 100))
        let window = NSWindow(contentRect: text.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = text
        window.center()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(text)
        pump(0.6)
        board.clearContents()
        board.setString("deneme", forType: .string)
        store.check()
        pump(0.2)
        NSApp.mainMenu = AppDelegate.editMenu()
        if NSApp.isActive, window.isKeyWindow, AXIsProcessTrusted() {
            tools.launcher.toggle(.clipboard)
            pump(0.3)
            tools.launcher.pickFirst()
            pump(0.5)
            print("  pencere yeniden önde:", window.isKeyWindow, "metin odakta:", window.firstResponder === text)
            check("seçince doğrudan yapıştırıyor", text.count == 1)
        } else {
            print("– doğrudan yapıştırma denenmedi: pencere öne gelmedi")
        }
        window.close()
        tools.stop()

        // Gerçek ekran görüntüsü (⇧⌘3)
        let folder = ScreenshotWatcher.folder.path(percentEncoded: false)
        func list() -> Set<String> { Set((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []) }
        let before = list()
        let watcher = ScreenshotWatcher()
        var copied: CFTimeInterval?
        watcher.onShot = { board.clearContents(); board.setData($0, forType: .png); copied = CACurrentMediaTime() }
        watcher.start()
        pump(0.5)
        let start = CACurrentMediaTime()
        press(20, [.maskShift, .maskCommand])
        while copied == nil, CACurrentMediaTime() - start < 9 { pump(0.02) }
        print("  önizleme açık mı:", ScreenshotWatcher.showsPreview)
        check("gerçek ekran görüntüsü panoda (\(copied.map { String(format: "%.1f sn", $0 - start) } ?? "gelmedi"))", copied != nil && board.data(forType: .png) != nil)
        pump(0.3)
        let new = list().subtracting(before).filter { !$0.hasPrefix(".") }
        if new.count == 1, copied != nil {
            try? FileManager.default.removeItem(atPath: "\(folder)/\(new.first!)")
            print("  denemenin dosyası silindi")
        } else {
            print("  silinmedi, elle bak:", new.sorted())
        }
        watcher.stop()
    }

    private static func tools(to folder: String) {
        let root = FileManager.default.temporaryDirectory.appending(path: "panel-tools-\(UUID().uuidString)")
        let board = NSPasteboard(name: .init("panel.deneme"))
        defer { board.releaseGlobally(); try? FileManager.default.removeItem(at: root) }
        func check(_ name: String, _ passed: Bool) { print(passed ? "✓" : "✗ HATA", name) }
        func picture(_ color: NSColor, _ type: NSBitmapImageRep.FileType = .png) -> Data {
            let image = NSImage(size: NSSize(width: 320, height: 200), flipped: false) { color.setFill(); $0.fill(); return true }
            return NSBitmapImageRep(data: image.tiffRepresentation!)!.representation(using: type, properties: [:])!
        }

        // Kopyalama geçmişi
        let store = ClipboardStore(folder: root.appending(path: "gecmis"), board: board)
        func copy(_ parts: [(NSPasteboard.PasteboardType, Data)]) {
            board.clearContents()
            for (type, data) in parts { board.setData(data, forType: type) }
            store.check()
            spin(0.15)
        }
        copy([(.string, Data(t("Toplantı yarın 15:00'te, sunumu unutma", "Meeting tomorrow at 3, bring the slides").utf8))])
        copy([(.string, Data(t("https://www.apple.com/tr", "https://www.apple.com").utf8))])
        copy([(.string, Data(t("Kalın yazı", "Bold text").utf8)), (.rtf, Data(#"{\rtf1\b Kal\'fdn yaz\'fd}"#.utf8)), (.png, picture(.red))])
        copy([(.png, picture(.systemTeal))])
        copy([(.tiff, NSImage(data: picture(.orange))!.tiffRepresentation!)])
        board.clearContents()
        board.writeObjects([URL(fileURLWithPath: "/System/Applications/Notes.app") as NSURL, URL(fileURLWithPath: "/System/Applications/Music.app") as NSURL])
        store.check(); spin(0.15)
        check("altı tür kaydedildi", store.history.entries.map(\.kind) == [.files, .image, .image, .text, .link, .text])
        copy([(.string, Data("gizli-parola-123".utf8)), (.init("org.nspasteboard.ConcealedType"), Data())])
        copy([(.string, Data("  \n ".utf8))])
        check("parola ve boşluk kaydedilmedi", store.history.entries.count == 6)
        copy([(.string, Data(t("https://www.apple.com/tr", "https://www.apple.com").utf8))])
        check("tekrar kopyalanan başa geçti, çoğalmadı", store.history.entries.count == 6 && store.history.entries[0].kind == .link)

        copy([(.tiff, NSImage(data: picture(.systemTeal))!.tiffRepresentation!)])
        check("aynı görsel başka biçimde gelince çoğalmadı", store.history.entries.count == 6 && store.history.entries[0].kind == .image)

        let rich = store.history.entries.first { $0.text == t("Kalın yazı", "Bold text") }!
        check("geri koyunca biçim korunuyor", store.restore(rich) && board.string(forType: .string) == t("Kalın yazı", "Bold text") && board.data(forType: .rtf) != nil && board.data(forType: .png) == nil)
        store.check(); spin(0.1)
        check("kendi kopyası yeniden sayılmadı", store.history.entries.count == 6 && store.history.entries[0].id == rich.id)
        let image = store.history.entries.last { $0.kind == .image }!
        check("görsel geri geliyor", store.restore(image) && board.data(forType: .png).flatMap(NSImage.init(data:))?.size.width == 320)
        let files = store.history.entries.first { $0.kind == .files }!
        check("iki dosya geri geliyor", store.restore(files) && (board.readObjects(forClasses: [NSURL.self]) as? [URL])?.count == 2)
        store.flush()
        let again = ClipboardStore(folder: root.appending(path: "gecmis"), board: board)
        check("yeniden açılınca liste duruyor", again.history == store.history && again.restore(rich))
        let path = root.appending(path: "gecmis").path(percentEncoded: false)
        func mode(_ p: String) -> Int { (try? FileManager.default.attributesOfItem(atPath: p)[.posixPermissions] as? Int) ?? 0 }
        again.flush()
        let names = (try? FileManager.default.contentsOfDirectory(atPath: path)) ?? []
        print("  klasör", String(mode(path), radix: 8), "dosyalar", names.count, Set(names.map { String(mode("\(path)/\($0)"), radix: 8) }))
        check("dosyaları yalnızca kullanıcı okuyabiliyor", mode(path) == 0o700 && names.allSatisfy { mode("\(path)/\($0)") == 0o600 } && names.count == 7)

        // Ekran görüntüsü
        let shots = root.appending(path: "Ekran")
        try? FileManager.default.createDirectory(at: shots, withIntermediateDirectories: true)
        let watcher = ScreenshotWatcher()
        var copied = 0
        watcher.onShot = { store.add(screenshot: $0); copied += 1 }
        watcher.start(folder: shots)
        spin(0.4)
        func save(_ name: String, _ data: Data, marked: Bool) {
            let hidden = shots.appending(path: "." + name), file = shots.appending(path: name)
            try? data.write(to: hidden)
            if marked { setxattr(hidden.path(percentEncoded: false), "com.apple.metadata:kMDItemIsScreenCapture", [UInt8]("bplist00".utf8), 8, 0, 0) }
            try? FileManager.default.moveItem(at: hidden, to: file)
        }
        save("indirilen.png", picture(.blue), marked: false)
        spin(0.4)
        check("başka resimler panoya geçmiyor", copied == 0)
        let before = CACurrentMediaTime()
        save("SS 1.png", picture(.green), marked: true)
        while copied == 0, CACurrentMediaTime() - before < 2 { spin(0.005) }
        check("ekran görüntüsü panoda (\(Int((CACurrentMediaTime() - before) * 1000)) ms)", copied == 1 && board.data(forType: .png) == picture(.green))
        save("SS 2.jpg", picture(.yellow, .jpeg), marked: true)
        spin(0.4)
        check("jpg de png olarak panoda", copied == 2 && board.data(forType: .png) != nil)
        watcher.stop()

        // Uyanık kalma: macOS'in kendi listesinden bakılır.
        func held() -> [String] {
            var all: Unmanaged<CFDictionary>?
            IOPMCopyAssertionsByProcess(&all)
            let mine = (all?.takeRetainedValue() as? [NSNumber: [[String: Any]]])?[NSNumber(value: getpid())] ?? []
            return mine.compactMap { $0[kIOPMAssertionTypeKey] as? String }
        }
        let awake = KeepAwake.shared
        var changes = 0
        awake.onChange = { changes += 1 }
        awake.set(true)
        check("uyanık: ekran da açık kalıyor", held() == [kIOPMAssertionTypePreventUserIdleDisplaySleep] && awake.end == nil)
        awake.configure(minutes: 60, displayMaySleep: false)
        let hour = awake.end?.timeIntervalSinceNow ?? 0
        awake.configure(minutes: 60, displayMaySleep: true)
        check("uyanık: 1 saat, ekran kapanabilir, tek kayıt", held() == [kIOPMAssertionTypePreventUserIdleSystemSleep] && abs(hour - 3600) < 2 && abs((awake.end?.timeIntervalSinceNow ?? 0) - hour) < 1)
        awake.set(false)
        check("kapatınca bırakıyor", held().isEmpty && !awake.isOn && awake.end == nil)
        awake.set(true, until: Date().addingTimeInterval(0.4))
        let on = awake.isOn
        spin(0.8)
        check("süre dolunca kendiliğinden bitiyor", on && !awake.isOn && held().isEmpty && changes == 4)
        awake.configure(minutes: 0, displayMaySleep: false)
        awake.onChange = {}

        // Arama penceresi
        let model = LauncherModel(clipboard: store, persistent: false)
        let launcher = Launcher(model: model)
        var opened: [URL] = [], copiedText: [String] = [], picked: [ClipEntry] = []
        model.open = { opened.append($0) }
        model.copy = { copiedText.append($0) }
        model.onPick = { picked.append($0) }
        model.tools.clipboardEnabled = true
        var window: NSWindow? { NSApp.windows.first { $0.isVisible && $0.title == t("Panel arama", "Panel search") } }
        func press(_ key: UInt16, _ flags: NSEvent.ModifierFlags = [], _ characters: String = "") {
            guard let window, let event = NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: window.windowNumber, context: nil,
                characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: key
            ) else { return }
            window.sendEvent(event)
            spin(0.05)
        }
        launcher.toggle(.search)
        spin(0.8)
        capture("\(folder)/ara-bos.png")
        model.query = t("muzik", "music"); spin(0.3); capture("\(folder)/ara-uygulama.png")
        check("\(model.query) → \(t("Müzik", "Music"))", model.rows.first?.id.hasSuffix("Music.app") == true)
        press(36)
        check("Enter uygulamayı açar ve pencere kapanır", opened.last?.lastPathComponent == "Music.app" && window == nil)
        launcher.toggle(.search); spin(0.2)
        check("yeniden açılınca boş", model.query.isEmpty && model.rows.isEmpty)
        model.query = t("1.250*%18", "1,250*18%"); spin(0.3); capture("\(folder)/ara-hesap.png")
        print("  hesap:", model.rows.first?.title ?? "-")
        press(36)
        check("Enter sonucu kopyalar", copiedText.count == 1)
        launcher.toggle(.search)
        model.query = "istanbul hava durumu"; spin(0.3); capture("\(folder)/ara-web.png")
        press(36)
        check("web araması", opened.last?.absoluteString.hasPrefix("https://www.google.com/search?q=istanbul%20hava") == true)
        launcher.toggle(.search)
        model.query = "youtube.com"; spin(0.2)
        check("adres web aramasından önce", model.rows.first?.id == "adres")
        press(53)
        check("Esc kapatır", window == nil)

        launcher.toggle(.clipboard); spin(0.4); capture("\(folder)/kopyalar.png")
        press(125); press(125); press(126)
        check("oklar gezdiriyor", model.selection == 1)
        let second = model.rows[1].id
        press(36)
        check("Enter seçileni verir", picked.last?.id.uuidString == second)
        launcher.toggle(.clipboard)
        let third = model.rows[2].id
        press(20, .command, "3")
        check("⌘3 üçüncüyü verir", picked.last?.id.uuidString == third)
        launcher.toggle(.clipboard)
        press(51, .option)
        check("⌥⌫ siler", store.history.entries.count == 5)
        model.query = t("toplanti", "meeting"); spin(0.1)
        check("Türkçe harfe takılmadan bulur", model.rows.count == 1)
        launcher.toggle(.clipboard)
        check("aynı kısayol kapatır", window == nil)
        store.clear(); store.flush()
        check("temizleyince dosya kalmıyor", (try? FileManager.default.contentsOfDirectory(atPath: path)) == ["liste.json"])

        // Ayarlar
        let settings = AppModel(persistent: false)
        settings.tab = .tools
        shoot(settings, nil, "\(folder)/araclar.png")
        settings.tools.clipboardShortcut = Shortcut(key: 8, [.command, .shift])
        settings.tools.clipboardEnabled = true
        settings.clipboardCount = { 12 }
        settings.showsPreview = false
        func hotkey(_ letter: String, _ action: ActionConfig) -> Hotkey { Hotkey(shortcut: KeyLayout.key(for: letter).map { Shortcut(key: $0, [.control, .option]) }, action: action) }
        settings.tools.hotkeys = [
            hotkey("m", .init(.openApp, target: "/System/Applications/Music.app")), hotkey("y", .init(.openURL, target: "youtube.com")), hotkey("d", .init(.darkMode)),
        ]
        shoot(settings, nil, "\(folder)/araclar-dolu.png")
        settings.showsHotkeys = true
        shoot(settings, nil, "\(folder)/araclar-kisayollar.png")
        shoot(settings, nil, "\(folder)/kisayol.png", hotkey: settings.tools.hotkeys[0].id)
        let new = Hotkey(action: .init(.openApp))
        settings.tools.hotkeys.append(new)
        shoot(settings, nil, "\(folder)/kisayol-yeni.png", hotkey: new.id)
    }

    private static func shoot(_ model: AppModel, _ page: Gesture?, _ path: String, hotkey: UUID? = nil) {
        let window = NSWindow(contentViewController: NSHostingController(rootView: ControlsView(model: model, open: page, hotkey: hotkey)))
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
