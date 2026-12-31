import AppKit
import PanelCore

/// Alt şeridin yaptığı işler. İkisi de zorla değil, nazikçe kapatır:
/// kaydedilmemiş belgesi olan uygulama sorusunu sorabilir.
@MainActor
enum Actions {
    /// Göstergede yazacak sonucu döner; yapılamadıysa nil.
    static func perform(_ action: SwipeAction) -> String? {
        switch action {
        case .quitApps:
            let apps = openApps
            apps.forEach { $0.terminate() }
            return apps.isEmpty ? "Açık uygulama yok" : "\(apps.count) uygulama kapatılıyor"
        case .shutDown:
            return ShutDown.run() ? "Mac kapanıyor" : nil
        }
    }

    /// Dock'ta görünen her uygulama. Finder macOS'in parçası olduğu için kalır.
    static var openApps: [NSRunningApplication] {
        NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && $0 != .current && $0.bundleIdentifier != "com.apple.finder"
        }
    }
}

/// Kapatma isteği, Apple menüsündeki "Sistemi Kapat" gibi loginwindow'a gider.
/// macOS bunun için bir kez kullanıcı onayı ister.
enum ShutDown {
    enum Permission { case granted, notAsked, denied }

    private static let shutDownEvent: AEEventID = 0x7368_7574 // 'shut'
    private static var loginWindow: NSAppleEventDescriptor { .init(bundleIdentifier: "com.apple.loginwindow") }

    static var permission: Permission { check(ask: false) }

    /// Onay penceresini gösterir. Yanıt gelene kadar beklediği için arka planda çalışır.
    static func requestPermission() async -> Permission {
        await Task.detached { check(ask: true) }.value
    }

    private static func check(ask: Bool) -> Permission {
        let target = loginWindow
        switch AEDeterminePermissionToAutomateTarget(target.aeDesc, AEEventClass(kCoreEventClass), shutDownEvent, ask) {
        case noErr: return .granted
        case OSStatus(errAEEventWouldRequireUserConsent): return .notAsked
        default: return .denied
        }
    }

    static func run() -> Bool {
        guard permission == .granted else { return false }
        let event = NSAppleEventDescriptor(
            eventClass: AEEventClass(kCoreEventClass), eventID: shutDownEvent, targetDescriptor: loginWindow,
            returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID)
        )
        return (try? event.sendEvent(options: [.noReply], timeout: 5)) != nil
    }

    static func openSystemSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")!)
    }
}
