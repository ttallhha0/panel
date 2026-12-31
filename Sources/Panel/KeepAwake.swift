import Foundation
import IOKit.pwr_mgt
import Observation

/// Mac'in kendiliğinden uyumasını engeller. Panel kapanırsa macOS engeli kendisi kaldırır.
@MainActor
@Observable
final class KeepAwake {
    static let shared = KeepAwake()
    /// Dakika; 0 kapatana kadar.
    static let durations = [0, 30, 60, 120, 240]

    private(set) var isOn = false
    /// Süreliyse biteceği an.
    private(set) var end: Date?
    @ObservationIgnored var onChange: () -> Void = {}
    @ObservationIgnored private var minutes = 0
    @ObservationIgnored private var displayMaySleep = false
    @ObservationIgnored private var assertion: IOPMAssertionID?
    @ObservationIgnored private var timer: Timer?

    static func title(_ minutes: Int) -> String {
        switch minutes {
        case 0: t("Kapatana kadar", "Until turned off")
        case ..<60: t("\(minutes) dakika", "\(minutes) minutes")
        case 60: t("1 saat", "1 hour")
        default: t("\(minutes / 60) saat", "\(minutes / 60) hours")
        }
    }

    /// Açıkken değişen süre şimdiden başlar; ekran seçeneği kalan süreye dokunmaz.
    func configure(minutes: Int, displayMaySleep: Bool) {
        let newDuration = minutes != self.minutes
        guard newDuration || displayMaySleep != self.displayMaySleep else { return }
        self.minutes = minutes
        self.displayMaySleep = displayMaySleep
        if isOn { start(until: newDuration ? deadline : end) }
    }

    func set(_ on: Bool, until end: Date? = nil) {
        guard on != isOn else { return }
        on ? start(until: end ?? deadline) : release()
        onChange()
    }

    private var deadline: Date? { minutes > 0 ? Date().addingTimeInterval(Double(minutes) * 60) : nil }

    private func start(until end: Date?) {
        var id: IOPMAssertionID = 0
        let type = displayMaySleep ? kIOPMAssertionTypePreventUserIdleSystemSleep : kIOPMAssertionTypePreventUserIdleDisplaySleep
        let result = IOPMAssertionCreateWithName(type as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn), "Panel" as CFString, &id)
        release()
        guard result == kIOReturnSuccess else { return }
        assertion = id
        isOn = true
        self.end = end
        guard let end else { return }
        let timer = Timer(fire: end, interval: 0, repeats: false) { [weak self] _ in MainActor.assumeIsolated { self?.set(false) } }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func release() {
        assertion.map { _ = IOPMAssertionRelease($0) }
        assertion = nil
        timer?.invalidate()
        timer = nil
        isOn = false
        end = nil
    }
}
