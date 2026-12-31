import AppKit
import PanelCore

/// Panel'in panoya koyduğu fotoğraf bir kez yapışır, sonra panodan kalkar.
///
/// macOS yapıştırmayı haber vermez. Bu yüzden fotoğraf panoya söz olarak konur: bir uygulama onu
/// isteyince macOS bize sorar, biz de o an ⌘V'ye basılmış mı diye bakarız. İzin istemez, arada
/// hiç çalışmaz. Emin olunamayan okumalarda (pano araçları, menüden yapıştırma) fotoğraf kalır.
@MainActor
final class OneTimePhoto: NSObject, NSPasteboardItemDataProvider {
    private let board: NSPasteboard
    private var png: Data?
    private var change = -1
    private var placed = 0.0
    private var read: PasteSign?
    private var retries = 0
    private var expected = -Double.infinity
    private var activated = -Double.infinity
    private var observer: NSObjectProtocol?

    init(board: NSPasteboard) {
        self.board = board
        super.init()
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.activated = CACurrentMediaTime() } }
    }

    deinit { observer.map(NSWorkspace.shared.notificationCenter.removeObserver) }

    /// Panodaki şu an bizim koyduğumuz fotoğraf mı?
    var isOnBoard: Bool { png != nil && board.changeCount == change }

    func put(_ png: Data) -> Bool {
        retries = 3
        return place(png)
    }

    /// Birazdan Panel'in kendisi yapıştıracak; o okuma kesin yapıştırmadır.
    func expectPaste() { expected = CACurrentMediaTime() }

    /// Panel kapanınca söz tutulamaz; fotoğrafın kendisini bırak.
    func leave() {
        guard isOnBoard, let png else { return }
        self.png = nil
        board.clearContents()
        board.setData(png, forType: .png)
    }

    private func place(_ png: Data) -> Bool {
        let item = NSPasteboardItem()
        item.setDataProvider(self, forTypes: [.png])
        board.clearContents()
        guard board.writeObjects([item]) else { return false }
        self.png = png
        change = board.changeCount
        placed = CACurrentMediaTime()
        read = nil
        return true
    }

    nonisolated func pasteboard(_ pasteboard: NSPasteboard?, item: NSPasteboardItem, provideDataForType type: NSPasteboard.PasteboardType) {
        MainActor.assumeIsolated { provide(item) }
    }

    nonisolated func pasteboardFinishedWithDataProvider(_ pasteboard: NSPasteboard) {
        // Başka bir şey kopyalandı; fotoğrafı bellekte tutma. Panoya burada bakmak bu haberi
        // yeniden doğurur ve sonsuz döngüye girer, o yüzden sonraya bırakılır.
        Task { @MainActor in if !isOnBoard { png = nil } }
    }

    private func provide(_ item: NSPasteboardItem) {
        guard let png else { return }
        item.setData(png, forType: .png)
        guard read == nil else { return }
        let now = CACurrentMediaTime(), state = CGEventSourceStateID.combinedSessionState
        read = PasteSign(
            time: now,
            key: now - CGEventSource.secondsSinceLastEventType(state, eventType: .keyDown),
            modifier: now - CGEventSource.secondsSinceLastEventType(state, eventType: .flagsChanged),
            commandDown: CGEventSource.flagsState(state).contains(.maskCommand)
        )
        let change = change
        Task {
            // Yapıştıran uygulama öbür biçimleri de okuyup bitirsin.
            try? await Task.sleep(for: .milliseconds(250))
            settle(change)
        }
    }

    private func settle(_ change: Int) {
        guard change == self.change, isOnBoard, let png, let read else { return }
        if read.time - expected < 1 || read.isPaste(placed: placed, activated: activated) {
            self.png = nil
            board.clearContents()
        } else if retries > 0 {
            // macOS okunan sözü bir daha sormaz; asıl yapıştırmayı görmek için yeniden koy.
            retries -= 1
            _ = place(png)
        }
    }
}
