import AppKit
import Bridge
import IOKit.pwr_mgt
import PanelCore

/// Harekete bağlanabilen işler. Uygulamaları ve Mac'i zorla değil, nazikçe
/// kapatır: kaydedilmemiş belgesi olan uygulama sorusunu sorabilir.
@MainActor
enum Actions {
    enum Outcome: Equatable {
        /// Göstergede yazacak sonuç; nil ise gösterge hemen kapanır.
        case done(String?)
        case failed(String)
        case needsPermission
    }

    static func perform(_ action: ActionConfig) -> Outcome {
        switch action.kind {
        case .none:
            return .done(nil)

        case .openApp, .openFile:
            guard let path = action.target, FileManager.default.fileExists(atPath: path) else {
                return .failed("\(action.targetName ?? "Dosya") bulunamadı")
            }
            NSWorkspace.shared.open(URL(fileURLWithPath: path))
            return .done("\(action.targetName ?? "") açılıyor")
        case .openURL:
            guard let url = action.url, NSWorkspace.shared.open(url) else { return .failed("Adres açılamadı") }
            return .done("\(action.targetName ?? "") açılıyor")
        case .runShortcut:
            guard let name = action.target, run("/usr/bin/shortcuts", ["run", name]) else { return .failed("Kestirme çalışmadı") }
            return .done("\(name) çalışıyor")

        case .quitApp:
            guard let id = action.target.flatMap(Bundle.init(path:))?.bundleIdentifier else {
                return .failed("\(action.targetName ?? "Uygulama") bulunamadı")
            }
            let apps = NSRunningApplication.runningApplications(withBundleIdentifier: id)
            guard !apps.isEmpty else { return .done("\(action.targetName ?? "Uygulama") zaten kapalı") }
            apps.forEach { $0.terminate() }
            return .done("\(action.targetName ?? "Uygulama") kapatılıyor")
        case .quitFrontApp:
            guard let app = NSWorkspace.shared.frontmostApplication, openApps.contains(app) else { return .done("Kapatılacak uygulama yok") }
            app.terminate()
            return .done("\(app.localizedName ?? "Uygulama") kapatılıyor")
        case .quitAllApps:
            let apps = openApps
            apps.forEach { $0.terminate() }
            return .done(apps.isEmpty ? "Açık uygulama yok" : "\(apps.count) uygulama kapatılıyor")

        case .playPause: return media(2)
        case .nextTrack: return media(4)
        case .previousTrack: return media(5)
        case .muteOutput:
            Audio.muted.toggle()
            return .done(Audio.muted ? "Ses kapalı" : "Ses açık")
        case .muteMic:
            guard let muted = Audio.micMuted, Audio.setMicMuted(!muted) else { return .failed("Mikrofon ayarlanamadı") }
            return .done(muted ? "Mikrofon açık" : "Mikrofon kapalı")
        case .setVolume:
            let amount = action.amount ?? ActionConfig.defaultAmount
            Levels.write(.volume, amount)
            if amount > 0 { Audio.muted = false }
            return .done("Ses %\(Int((amount * 100).rounded()))")
        case .setBrightness:
            let amount = action.amount ?? ActionConfig.defaultAmount
            Levels.write(.brightness, amount)
            return .done("Parlaklık %\(Int((amount * 100).rounded()))")

        case .darkMode:
            let on = !PBDarkModeGet()
            return PBDarkModeSet(on) ? .done(on ? "Koyu görünüm" : "Açık görünüm") : .failed("Görünüm değişmedi")
        case .nightShift:
            var on = false
            guard PBNightShiftGet(&on), PBNightShiftSet(!on) else { return .failed("Night Shift kullanılamıyor") }
            return .done(on ? "Night Shift kapalı" : "Night Shift açık")
        case .trueTone:
            var on = false
            guard PBTrueToneGet(&on), PBTrueToneSet(!on) else { return .failed("True Tone kullanılamıyor") }
            return .done(on ? "True Tone kapalı" : "True Tone açık")
        case .screenSaver:
            return system("/System/Library/CoreServices/ScreenSaverEngine.app")
        case .displaySleep:
            // Parmak kalkarken ekran yeniden uyanmasın diye kısa bir pay.
            later(0.6) { _ = run("/usr/bin/pmset", ["displaysleepnow"]) }
            return .done(nil)

        case .lockScreen:
            return PBLockScreen() ? .done(nil) : .failed("Kilitlenemedi")
        case .screenshot:
            return system("/System/Applications/Utilities/Screenshot.app")
        case .missionControl:
            return system("/System/Applications/Mission Control.app")
        case .showDesktop:
            return system("/System/Applications/Mission Control.app", ["1"])
        case .keepAwake:
            return .done(toggleKeepAwake() ? "Mac uyanık kalacak" : "Mac normal uyuyacak")
        case .sleep:
            later(0.8) { _ = run("/usr/bin/pmset", ["sleepnow"]) }
            return .done("Mac uyuyor")
        case .restart:
            guard LoginWindow.permission == .granted else { return .needsPermission }
            return LoginWindow.send(.restart) ? .done("Mac yeniden başlıyor") : .failed("Yeniden başlatılamadı")
        case .shutDown:
            guard LoginWindow.permission == .granted else { return .needsPermission }
            return LoginWindow.send(.shutDown) ? .done("Mac kapanıyor") : .failed("Mac kapatılamadı")
        }
    }

    /// Dock'ta görünen her uygulama. Finder macOS'in parçası olduğu için kalır.
    static var openApps: [NSRunningApplication] {
        NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && $0 != .current && $0.bundleIdentifier != "com.apple.finder"
        }
    }

    // MARK: -

    private static func media(_ command: Int32) -> Outcome {
        PBNowPlayingCommand(command) ? .done(nil) : .failed("Çalan bir şey yok")
    }

    private static func system(_ path: String, _ arguments: [String] = []) -> Outcome {
        guard FileManager.default.fileExists(atPath: path) else { return .failed("Bu Mac'te bulunamadı") }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.arguments = arguments
        // Gösterge kaybolsun ki ekran görüntüsüne girmesin.
        later(0.35) { NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path), configuration: configuration) }
        return .done(nil)
    }

    private static func later(_ delay: Double, _ work: @escaping @MainActor () -> Void) {
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(delay))
            work()
        }
    }

    private static func run(_ tool: String, _ arguments: [String]) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        return (try? process.run()) != nil
    }

    private static var assertion: IOPMAssertionID?

    private static func toggleKeepAwake() -> Bool {
        if let current = assertion {
            IOPMAssertionRelease(current)
            assertion = nil
            return false
        }
        var id: IOPMAssertionID = 0
        let result = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
            "Panel: uyanık tut" as CFString, &id
        )
        if result == kIOReturnSuccess { assertion = id }
        return assertion != nil
    }
}

/// Kapatma ve yeniden başlatma istekleri, Apple menüsündeki gibi loginwindow'a gider.
/// macOS bunun için bir kez kullanıcı onayı ister.
enum LoginWindow {
    enum Permission { case granted, notAsked, denied }
    enum Request: AEEventID {
        case shutDown = 0x7368_7574 // 'shut'
        case restart = 0x7265_7374 // 'rest'
    }

    private static var target: NSAppleEventDescriptor { .init(bundleIdentifier: "com.apple.loginwindow") }

    static var permission: Permission { check(ask: false) }

    /// Onay penceresini gösterir. Yanıt gelene kadar beklediği için arka planda çalışır.
    static func requestPermission() async -> Permission {
        await Task.detached { check(ask: true) }.value
    }

    private static func check(ask: Bool) -> Permission {
        let target = target
        switch AEDeterminePermissionToAutomateTarget(target.aeDesc, AEEventClass(kCoreEventClass), Request.shutDown.rawValue, ask) {
        case noErr: return .granted
        case OSStatus(errAEEventWouldRequireUserConsent): return .notAsked
        default: return .denied
        }
    }

    static func send(_ request: Request) -> Bool {
        let event = NSAppleEventDescriptor(
            eventClass: AEEventClass(kCoreEventClass), eventID: request.rawValue, targetDescriptor: target,
            returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID)
        )
        return (try? event.sendEvent(options: [.noReply], timeout: 5)) != nil
    }

    static func openSystemSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")!)
    }
}
