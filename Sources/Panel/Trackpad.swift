import AppKit
import Bridge
import PanelCore

/// Ham dokunuş karelerini ana iş parçacığına taşır.
@MainActor
final class TrackpadReader {
    static let shared = TrackpadReader()

    var onFrame: ([Contact]) -> Void = { _ in }
    /// Kareler parmak kalkmadan kesildi. Kalkış sayılmamalı.
    var onLost: () -> Void = {}
    private(set) var deviceCount = 0

    private var watchdog: Timer?
    private var restart: DispatchWorkItem?

    func start() {
        connect()
        PBTrackpadWatch {
            MainActor.assumeIsolated { TrackpadReader.shared.scheduleRestart() }
        }
        // Uyku sonrası sürücü eski aboneliği sessizce düşürüyor.
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated { TrackpadReader.shared.scheduleRestart() }
        }
    }

    func stop() {
        PBTrackpadStop()
        deviceCount = 0
    }

    private func connect() {
        deviceCount = Int(PBTrackpadStart { device, touches, count in
            // Sürücünün iş parçacığındayız: kopyala ve hemen çık.
            let contacts = (0..<Int(count)).map { i -> Contact in
                let t = touches![i]
                return Contact(
                    id: Int(device) * 1000 + Int(t.identifier),
                    position: CGPoint(x: CGFloat(t.x), y: CGFloat(t.y)),
                    major: CGFloat(t.major), minor: CGFloat(t.minor), angle: CGFloat(t.angle)
                )
            }
            DispatchQueue.main.async {
                MainActor.assumeIsolated { TrackpadReader.shared.deliver(contacts) }
            }
        })
    }

    private func scheduleRestart() {
        restart?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.onLost()
            self?.connect()
        }
        restart = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: work)
    }

    private func deliver(_ contacts: [Contact]) {
        watchdog?.invalidate()
        watchdog = nil
        if !contacts.isEmpty {
            watchdog = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated { self?.onLost() }
            }
        }
        onFrame(contacts)
    }
}

/// Kenarda kaydırırken imleci yerinde tutar.
@MainActor
final class CursorLock {
    private var anchor: CGPoint?

    static var location: CGPoint { CGEvent(source: nil)?.location ?? .zero }

    func lock(at point: CGPoint) {
        guard anchor == nil else { return }
        anchor = point
        CGAssociateMouseAndMouseCursorPosition(0)
        CGWarpMouseCursorPosition(point)
    }

    /// Bağ koparılmış olsa da imleç kaçarsa geri getirir.
    func hold() {
        guard let anchor else { return }
        let now = Self.location
        if abs(now.x - anchor.x) > 0.5 || abs(now.y - anchor.y) > 0.5 { CGWarpMouseCursorPosition(anchor) }
    }

    func unlock() {
        guard anchor != nil else { return }
        anchor = nil
        CGAssociateMouseAndMouseCursorPosition(1)
    }
}
