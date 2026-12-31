import AppKit
import Bridge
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

    static var openLauncher: (LauncherModel.Mode) -> Void = { _ in }

    static func perform(_ action: ActionConfig) -> Outcome {
        switch action.kind {
        case .none:
            return .done(nil)

        case .openApp, .openFile:
            guard let path = action.target, FileManager.default.fileExists(atPath: path) else {
                return .failed(t("\(action.targetName ?? "Dosya") bulunamadı", "\(action.targetName ?? "File") not found"))
            }
            NSWorkspace.shared.open(URL(fileURLWithPath: path))
            return .done(opening(action))
        case .openURL:
            guard let url = action.url, NSWorkspace.shared.open(url) else { return .failed(t("Adres açılamadı", "Couldn't open the address")) }
            return .done(opening(action))
        case .runShortcut:
            guard let name = action.target, run("/usr/bin/shortcuts", ["run", name]) else { return .failed(t("Kestirme çalışmadı", "The shortcut didn't run")) }
            return .done(t("\(name) çalışıyor", "Running \(name)"))

        case .quitApp:
            guard let id = action.target.flatMap(Bundle.init(path:))?.bundleIdentifier else {
                return .failed(t("\(action.targetName ?? "Uygulama") bulunamadı", "\(action.targetName ?? "App") not found"))
            }
            let apps = NSRunningApplication.runningApplications(withBundleIdentifier: id)
            guard !apps.isEmpty else { return .done(t("\(action.targetName ?? "Uygulama") zaten kapalı", "\(action.targetName ?? "App") isn't open")) }
            apps.forEach { $0.terminate() }
            return .done(quitting(action.targetName))
        case .quitFrontApp:
            guard let app = NSWorkspace.shared.frontmostApplication, openApps.contains(app) else { return .done(t("Kapatılacak uygulama yok", "No app to quit")) }
            app.terminate()
            return .done(quitting(app.localizedName))
        case .quitAllApps:
            let apps = openApps
            apps.forEach { $0.terminate() }
            return .done(apps.isEmpty ? t("Açık uygulama yok", "No open apps") : t("\(apps.count) uygulama kapatılıyor", apps.count == 1 ? "Quitting 1 app" : "Quitting \(apps.count) apps"))

        case .playPause: return media(2)
        case .nextTrack: return media(4)
        case .previousTrack: return media(5)
        case .muteOutput:
            Audio.muted.toggle()
            return .done(Audio.muted ? t("Ses kapalı", "Sound off") : t("Ses açık", "Sound on"))
        case .muteMic:
            guard let muted = Audio.micMuted, Audio.setMicMuted(!muted) else { return .failed(t("Mikrofon ayarlanamadı", "Couldn't change the microphone")) }
            return .done(muted ? t("Mikrofon açık", "Microphone on") : t("Mikrofon kapalı", "Microphone off"))
        case .setVolume:
            let amount = action.amount ?? ActionConfig.defaultAmount
            Levels.write(.volume, amount)
            if amount > 0 { Audio.muted = false }
            return .done(t("Ses \(percent(amount))", "Volume \(percent(amount))"))
        case .setBrightness:
            let amount = action.amount ?? ActionConfig.defaultAmount
            Levels.write(.brightness, amount)
            return .done(t("Parlaklık \(percent(amount))", "Brightness \(percent(amount))"))

        case .darkMode:
            let on = !PBDarkModeGet()
            return PBDarkModeSet(on) ? .done(on ? t("Koyu görünüm", "Dark mode") : t("Açık görünüm", "Light mode")) : .failed(t("Görünüm değişmedi", "The appearance didn't change"))
        case .nightShift:
            var on = false
            guard PBNightShiftGet(&on), PBNightShiftSet(!on) else { return .failed(t("Night Shift kullanılamıyor", "Night Shift isn't available")) }
            return .done(on ? t("Night Shift kapalı", "Night Shift off") : t("Night Shift açık", "Night Shift on"))
        case .trueTone:
            var on = false
            guard PBTrueToneGet(&on), PBTrueToneSet(!on) else { return .failed(t("True Tone kullanılamıyor", "True Tone isn't available")) }
            return .done(on ? t("True Tone kapalı", "True Tone off") : t("True Tone açık", "True Tone on"))
        case .screenSaver:
            return system("/System/Library/CoreServices/ScreenSaverEngine.app")
        case .displaySleep:
            // Parmak kalkarken ekran yeniden uyanmasın diye kısa bir pay.
            later(1.2) { _ = run("/usr/bin/pmset", ["displaysleepnow"]) }
            return .done(nil)

        case .searchBar, .clipboardHistory:
            openLauncher(action.kind == .searchBar ? .search : .clipboard)
            return .done(nil)

        case .lockScreen:
            return PBLockScreen() ? .done(nil) : .failed(t("Kilitlenemedi", "Couldn't lock"))
        case .screenshot:
            ScreenshotWatcher.preferStill()
            return system("/System/Applications/Utilities/Screenshot.app")
        case .missionControl:
            return system("/System/Applications/Mission Control.app")
        case .showDesktop:
            return system("/System/Applications/Mission Control.app", ["1"])
        case .keepAwake:
            let awake = KeepAwake.shared
            awake.set(!awake.isOn)
            guard awake.isOn else { return .done(t("Mac normal uyuyacak", "Your Mac can sleep again")) }
            return .done(awake.end.map { t("Mac uyanık, bitiş \(clock($0))", "Keeping awake until \(clock($0))") } ?? t("Mac uyanık kalacak", "Keeping your Mac awake"))
        case .sleep:
            later(1.2) { _ = run("/usr/bin/pmset", ["sleepnow"]) }
            return .done(t("Mac uyuyor", "Going to sleep"))
        case .restart:
            guard LoginWindow.permission == .granted else { return .needsPermission }
            return LoginWindow.send(.restart) ? .done(t("Mac yeniden başlıyor", "Restarting")) : .failed(t("Yeniden başlatılamadı", "Couldn't restart"))
        case .shutDown:
            guard LoginWindow.permission == .granted else { return .needsPermission }
            return LoginWindow.send(.shutDown) ? .done(t("Mac kapanıyor", "Shutting down")) : .failed(t("Mac kapatılamadı", "Couldn't shut down"))
        }
    }

    /// Dock'ta görünen her uygulama. Finder macOS'in parçası olduğu için kalır.
    static var openApps: [NSRunningApplication] {
        NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && $0 != .current && $0.bundleIdentifier != "com.apple.finder"
        }
    }

    // MARK: -

    private static func opening(_ action: ActionConfig) -> String {
        t("\(action.targetName ?? "") açılıyor", "Opening \(action.targetName ?? "")")
    }

    private static func quitting(_ name: String?) -> String {
        t("\(name ?? "Uygulama") kapatılıyor", "Quitting \(name ?? "app")")
    }

    private static func media(_ command: Int32) -> Outcome {
        PBNowPlayingCommand(command) ? .done(nil) : .failed(t("Çalan bir şey yok", "Nothing is playing"))
    }

    private static func system(_ path: String, _ arguments: [String] = []) -> Outcome {
        guard FileManager.default.fileExists(atPath: path) else { return .failed(t("Bu Mac'te bulunamadı", "Not found on this Mac")) }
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
