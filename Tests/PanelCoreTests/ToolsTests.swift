import Foundation
import Testing
@testable import PanelCore

@Suite("Hesap makinesi") struct CalculatorTests {
    private func turkish(_ text: String) -> Double? { Calculator.evaluate(text, decimalComma: true) }

    @Test(arguments: [
        ("2+3*4", 14.0), ("(2+3)*4", 20), ("12,5*4", 50), ("12.5*4", 50), ("10/4", 2.5), ("7 x 8", 56), ("7×8÷2", 28),
        ("2^10", 1024), ("2^3^2", 512), ("-3^2", -9), ("2^-1", 0.5), ("5--3", 8), ("2(3+4)", 14), ("(1+2)(3+4)", 21), ("(2+3)4", 20),
        ("200+%18", 236), ("200+18%", 236), ("200-%25", 150), ("200*18%", 36), ("%20*50", 10), ("80*%50+1", 41),
        ("1.500+1", 1501), ("1.234,5*2", 2469), ("1.000.000/4", 250_000), ("0.125*8", 1), ("1,250+1", 2.25), (",5+1", 1.5),
        ("karekök 81", 9), ("√16+1", 5), ("sqrt(9)*2", 6), ("2√9", 6), ("12+5=", 17), ("2pi", 2 * Double.pi),
    ]) func computes(text: String, expected: Double) {
        #expect(text == "2pi" ? turkish(text) == nil : abs((turkish(text) ?? .nan) - expected) < 1e-9, "\(text) → \(String(describing: turkish(text)))")
    }

    @Test func piWorksInsideACalculation() {
        #expect(abs((turkish("2*pi") ?? 0) - 2 * .pi) < 1e-9)
        #expect(abs((turkish("2pi+0") ?? 0) - 2 * .pi) < 1e-9)
    }

    @Test(arguments: [
        "", "2026", "-", "12+", "(3+4", "3+4)", "5 5+1", "iphone 15", "c++", "1/0", "12/05/2026", "0532-123-45-67",
        "1.2.3+1", "1,2.3,4+1", "a4 kağıt 80x100", "()", "%", "2**3", "24/7 açık market",
    ]) func otherTextIsNotMath(text: String) {
        #expect(turkish(text) == nil)
    }

    @Test func separatorsFollowTheRegion() {
        #expect(Calculator.evaluate("1,500+1", decimalComma: false) == 1501)
        #expect(Calculator.evaluate("1.500+1", decimalComma: false) == 2.5)
        #expect(Calculator.format(1234567.5, decimalComma: true, grouping: true) == "1.234.567,5")
        #expect(Calculator.format(1234567.5, decimalComma: false, grouping: true) == "1,234,567.5")
        #expect(Calculator.format(1234567.5, decimalComma: true, grouping: false) == "1234567,5")
        #expect(Calculator.format(0.1 + 0.2, decimalComma: true, grouping: true) == "0,3")
        #expect(Calculator.format(1.0 / 3, decimalComma: true, grouping: true) == "0,3333333333")
        #expect(Calculator.format(-0.0, decimalComma: true, grouping: true) == "0")
    }

    @Test func randomTextNeverCrashes() {
        var random = SystemRandomNumberGenerator()
        let pool = Array("0123456789.,+-*/^%()√ xπ=ık")
        for _ in 0..<20_000 {
            _ = turkish(String((0..<Int.random(in: 0...12, using: &random)).map { _ in pool.randomElement(using: &random)! }))
        }
    }
}

@Suite("Arama") struct MatcherTests {
    private func score(_ query: String, _ name: String) -> Int? { Matcher.score(Matcher.fold(query), in: Matcher.fold(name)) }

    @Test func ignoresCaseAndTurkishLetters() {
        #expect(score("muzik", "Müzik") == 100)
        #expect(score("ISTANBUL", "istanbul") == 100)
        #expect(score("SİSTEM", "Sistem Ayarları") == 90)
        #expect(score("ayarlari", "Sistem Ayarları") == 75)
        #expect(score("onizleme", "Önizleme") == 100)
    }

    @Test func betterMatchesScoreHigher() {
        #expect(score("vsc", "Visual Studio Code") == 60)
        #expect(score("code", "Visual Studio Code")! > score("vsc", "Visual Studio Code")!)
        #expect(score("saf", "Safari")! > score("afa", "Safari")!)
        #expect(score("fa", "Safari") == nil) // iki harf ortadan eşleşirse liste gürültüye boğulur
        #expect(score("xyz", "Safari") == nil)
        #expect(score("", "Safari") == nil)
    }

    @Test func webSearchesAreEncoded() {
        #expect(WebEngine.google.url(for: "c++ & ş")?.absoluteString == "https://www.google.com/search?q=c%2B%2B%20%26%20%C5%9F"
            || WebEngine.google.url(for: "c++ & ş")?.absoluteString == "https://www.google.com/search?q=c%2B%2B%20%26%20ş")
        for engine in WebEngine.allCases { #expect(engine.url(for: "hava durumu?#/")?.host != nil) }
    }
}

@Suite("Son kopyalananlar") struct ClipHistoryTests {
    private func entry(_ text: String) -> ClipEntry { ClipEntry(kind: .text, text: text, fingerprint: text) }

    @Test func newestFirstWithoutRepeats() {
        var history = ClipHistory()
        let first = entry("bir")
        #expect(history.add(first).isEmpty)
        _ = history.add(entry("iki"))
        #expect(history.add(entry("bir")) == [first.id]) // eskisinin dosyası silinir
        #expect(history.entries.map(\.text) == ["bir", "iki"])
    }

    @Test func oldestFallOff() {
        var history = ClipHistory(limit: 3)
        let entries = ["a", "b", "c", "d"].map(entry)
        let dropped = entries.flatMap { history.add($0) }
        #expect(dropped == [entries[0].id])
        #expect(history.entries.map(\.text) == ["d", "c", "b"])
        history.touch(entries[1].id)
        #expect(history.entries.map(\.text) == ["b", "d", "c"])
        history.remove(entries[3].id)
        #expect(history.entries.map(\.text) == ["b", "c"])
    }

    @Test func searchMatchesEveryWord() {
        var history = ClipHistory()
        for text in ["Toplantı yarın 15:00'te", "İstanbul uçak bileti", "https://ornek.com"] { _ = history.add(entry(text)) }
        #expect(history.search("bilet istanbul").map(\.text) == ["İstanbul uçak bileti"])
        #expect(history.search("  ").count == 3)
        #expect(history.search("yok").isEmpty)
    }

    @Test func linksAreRecognized() {
        #expect(ClipEntry.kind(of: " https://ornek.com/a?b=1\n") == .link)
        #expect(ClipEntry.kind(of: "https://ornek.com bak") == .text)
        #expect(ClipEntry.kind(of: "merhaba") == .text)
    }
}

@Suite("Araç ayarları") struct ToolsConfigTests {
    @Test func shortcutsThatWouldBreakAppsAreRefused() {
        #expect(Shortcut.commandSpace.problem == nil)
        #expect(Shortcut(key: 8, [.command, .shift]).problem == nil) // ⇧⌘C
        #expect(Shortcut(key: 9, [.control, .option]).problem == nil)
        #expect(Shortcut(key: 8, .command).problem == .usedByApps) // ⌘C
        #expect(Shortcut(key: 12, .option).problem == .typesCharacter) // ⌥Q = @
        #expect(Shortcut(key: 12, [.option, .shift]).problem == .typesCharacter)
        #expect(Shortcut(key: 49, .option).problem == nil) // ⌥Boşluk
        #expect(Shortcut(key: 8, .shift).problem == .needsModifier)
        #expect(Shortcut(key: 96, []).problem == nil) // F5
        #expect(Shortcut(key: 8, [.command, .shift]).modifiers.symbols == "⇧⌘")
    }

    @Test func removedShortcutStaysRemoved() throws {
        var config = ToolsConfig()
        config.searchShortcut = nil
        config.clipboardShortcut = Shortcut(key: 8, [.command, .shift])
        config.engine = .yandex
        config.pastesPhotosOnce = false
        config.awakeMinutes = 60
        config.awakeLetsDisplaySleep = true
        config.hotkeys = [Hotkey(shortcut: Shortcut(key: 1, [.control, .option]), action: .init(.openApp, target: "/A.app")), Hotkey(action: .init(.darkMode))]
        #expect(try JSONDecoder().decode(ToolsConfig.self, from: JSONEncoder().encode(config)) == config)
        #expect(try JSONDecoder().decode(ToolsConfig.self, from: Data("{}".utf8)) == ToolsConfig())
        let broken = try JSONDecoder().decode(ToolsConfig.self, from: Data(#"{"engine":"altavista","pastesDirectly":true}"#.utf8))
        #expect(broken.engine == .google && broken.pastesDirectly)
    }
}

@Suite struct PasteSignTests {
    private func isPaste(key: Double, modifier: Double = 9.9, command: Bool = true, placed: Double = 5, activated: Double = 1) -> Bool {
        PasteSign(time: 10, key: key, modifier: modifier, commandDown: command).isPaste(placed: placed, activated: activated)
    }

    @Test func commandV() {
        #expect(isPaste(key: 9.98))
        #expect(isPaste(key: 9.9, modifier: 9.95, command: false)) // ⌘ hemen bırakıldı
        #expect(isPaste(key: 9.98, modifier: 7)) // ⌘ uzun süredir basılı
    }

    @Test func otherReadsKeepThePhoto() {
        #expect(!isPaste(key: 8)) // pano aracı kendiliğinden okudu
        #expect(!isPaste(key: 9.98, modifier: 7, command: false)) // yazı yazılırken okundu
        #expect(!isPaste(key: 9.8, placed: 9.9)) // ⇧⌘3'ün kendi tuşu
        #expect(!isPaste(key: 9.8, modifier: 9.95, command: false, activated: 9.97)) // ⌘⇥ ile geçilen uygulama okudu
        #expect(!isPaste(key: 9.98, activated: 10.1)) // geçiş haberi okumadan sonra geldi
    }
}

@Suite struct LanguageTests {
    @Test func firstLaunch() {
        #expect(Language.preferred(["en-TR", "tr-TR"], region: "TR") == .turkish)
        #expect(Language.preferred(["en-US", "tr-US"], region: "US") == .turkish)
        #expect(Language.preferred(["en-GB"], region: "TR") == .turkish)
        #expect(Language.preferred(["en-US"], region: "US") == .english)
        #expect(Language.preferred(["de-DE", "en-DE"], region: "DE") == .english)
        #expect(Language.preferred([], region: nil) == .english)
    }

    @Test func searchUsesTheVisibleText() {
        var history = ClipHistory()
        _ = history.add(ClipEntry(kind: .image, text: "Görsel 320 × 200", fingerprint: "a"))
        _ = history.add(ClipEntry(kind: .text, text: "elma", fingerprint: "b"))
        #expect(history.search("image").isEmpty)
        #expect(history.search("image", in: { $0.kind == .image ? "\($0.text) Image" : $0.text }).map(\.fingerprint) == ["a"])
    }
}

@Suite struct HotkeyTests {
    @Test func readiness() {
        let keys = Shortcut(key: 1, [.control, .option])
        #expect(Hotkey(action: .init(.openApp)).isEmpty)
        #expect(!Hotkey(shortcut: keys, action: .init(.openApp)).isReady && !Hotkey(shortcut: keys, action: .init(.openApp)).isEmpty)
        #expect(Hotkey(shortcut: keys, action: .init(.darkMode)).isReady)
        #expect(!Hotkey(action: .init(.darkMode)).isReady)
    }

    @Test func oneShortcutOneJob() {
        var config = ToolsConfig()
        let a = Shortcut(key: 1, [.control, .option]), b = Shortcut(key: 2, [.control, .option])
        config.hotkeys = [Hotkey(shortcut: a, action: .init(.darkMode)), Hotkey(shortcut: b, action: .init(.muteMic)), Hotkey(action: .init(.none))]
        #expect(config.usedShortcuts(except: a) == [.commandSpace, b])
        #expect(config.usedShortcuts(except: config.searchShortcut) == [a, b])
        #expect(config.usedShortcuts(except: nil) == [.commandSpace, a, b])
    }

    /// Daha yeni bir sürümde eklenen bir iş, eski sürümde yalnızca kendi satırını kaybettirir.
    @Test func unreadableHotkeyDoesNotTakeOthers() throws {
        var config = ToolsConfig()
        config.hotkeys = [Hotkey(shortcut: .commandSpace, action: .init(.darkMode)), Hotkey(action: .init(.muteMic))]
        let text = String(decoding: try JSONEncoder().encode(config), as: UTF8.self).replacingOccurrences(of: "muteMic", with: "gelecekteki")
        #expect(try JSONDecoder().decode(ToolsConfig.self, from: Data(text.utf8)).hotkeys == [config.hotkeys[0]])
    }
}
