import AppKit

/// Panel'in penceresi kapanınca klavye, en son kullandığın uygulamaya döner.
@MainActor
enum Focus {
    private static var last: NSRunningApplication?
    private static var observer: NSObjectProtocol?

    static func start() {
        last = NSWorkspace.shared.frontmostApplication.flatMap { $0 == .current ? nil : $0 }
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated { if let app, app != .current { last = app } }
        }
    }

    /// Başka bir uygulamaya tıklandıysa ya da Panel'in başka penceresi açıksa dokunmaz.
    static func giveBack() {
        DispatchQueue.main.async {
            guard NSApp.isActive, !NSApp.windows.contains(where: { $0.isVisible && $0.canBecomeKey }), let last, !last.isTerminated else { return }
            NSApp.yieldActivation(to: last)
            last.activate(from: .current)
        }
    }
}
