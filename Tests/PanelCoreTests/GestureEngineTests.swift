import CoreGraphics
import Foundation
import Testing
@testable import PanelCore

/// Sentetik parmaklarla motoru süren küçük yardımcı. 100 Hz, gerçek trackpad gibi.
private final class Rig {
    let engine = GestureEngine()
    var events: [GestureEngine.Event] = []
    var time = 0.0

    init(_ change: (inout PanelConfig) -> Void = { _ in }) {
        var config = PanelConfig()
        change(&config)
        engine.settings = .init(config)
        engine.onEvent = { [unowned self] in events.append($0) }
    }

    func frame(_ points: [CGPoint]) {
        time += 0.01
        engine.process(points.enumerated().map { Contact(id: $0.offset, position: $0.element) }, at: time)
    }

    func drag(_ a: (CGFloat, CGFloat), _ b: (CGFloat, CGFloat), steps: Int = 50) {
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps)
            frame([CGPoint(x: a.0 + (b.0 - a.0) * t, y: a.1 + (b.1 - a.1) * t)])
        }
    }

    /// `corner` köşesine yaslı, yarıçapı milimetre olan daire. Köşeye en yakın noktadan başlar.
    func circle(corner: (CGFloat, CGFloat), radius: CGFloat, turn: Turn, laps: CGFloat = 1, steps: Int = 60, wobble: CGFloat = 0, margin: CGFloat = 0.02) {
        let r = radius / 125
        let cx = corner.0 == 0 ? r + margin : 1 - r - margin
        let cy = corner.1 == 0 ? r + margin : Pad.aspect - r - margin
        let start = atan2(corner.1 == 0 ? -1.0 : 1.0, corner.0 == 0 ? -1.0 : 1.0)
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let angle = start + (turn == .clockwise ? 1 : -1) * t * laps * 2 * .pi
            let rr = r * (1 + wobble * sin(angle * 3)) // yamuk el çizimi
            frame([CGPoint(x: cx + rr * cos(angle), y: (cy + rr * 0.9 * sin(angle)) / Pad.aspect)])
        }
    }

    func lift() { frame([]) }

    var total: CGFloat {
        events.reduce(0) { if case .dialMoved(_, let d) = $1 { $0 + d } else { $0 } }
    }
    var fired: [Trigger] {
        events.compactMap { if case .triggerFired(let t) = $0 { t } else { nil } }
    }
}

@Suite("Kaydırarak ayarlama") struct DialTests {
    @Test func sidesMoveUpAndDown() {
        let rig = Rig()
        rig.drag((0.02, 0.8), (0.02, 0.3))
        rig.lift()
        #expect(rig.events.first == .dialBegan(.left))
        #expect(rig.events.last == .dialEnded(.left))
        #expect(rig.total > 0.5 && rig.total < 0.6)

        rig.events = []
        rig.drag((0.98, 0.3), (0.98, 0.6))
        rig.lift()
        #expect(rig.events.first == .dialBegan(.right))
        #expect(rig.total < -0.2)
    }

    @Test func topMovesLeftAndRight() {
        let rig = Rig()
        rig.drag((0.3, 0.03), (0.7, 0.04))
        rig.lift()
        #expect(rig.events.first == .dialBegan(.top))
        #expect(rig.total > 0.3 && rig.total < 0.4)
        rig.events = []
        rig.drag((0.7, 0.03), (0.3, 0.03))
        rig.lift()
        #expect(rig.total < -0.3)
    }

    @Test func eachStripHasItsOwnSensitivity() {
        let rig = Rig { $0.left.sensitivity = 0.5; $0.right.sensitivity = 2 }
        rig.drag((0.02, 0.75), (0.02, 0.3))
        rig.lift()
        let slow = rig.total
        rig.events = []
        rig.drag((0.98, 0.75), (0.98, 0.3))
        rig.lift()
        #expect(abs(rig.total / slow - 4) < 0.01)
    }

    @Test func slidesFromTheCornersStillWork() {
        let rig = Rig()
        rig.drag((0.02, 0.98), (0.025, 0.4))
        rig.lift()
        #expect(rig.events.first == .dialBegan(.left))
        rig.events = []
        rig.drag((0.98, 0.97), (0.97, 0.4))
        rig.lift()
        #expect(rig.events.first == .dialBegan(.right))
        rig.events = []
        rig.drag((0.02, 0.03), (0.5, 0.04))
        rig.lift()
        #expect(rig.events.first == .dialBegan(.top))
        #expect(rig.fired.isEmpty)
    }

    @Test(arguments: [(0.02, 0.5), (0.5, 0.03)]) func restingFingerDoesNotFlicker(x: Double, y: Double) {
        let rig = Rig()
        x < 0.1 ? rig.drag((x, 0.8), (x, y)) : rig.drag((0.3, y), (x, y))
        rig.events = []
        for i in 0..<300 {
            let noise = i % 2 == 0 ? 0.0015 : -0.0015
            rig.frame([CGPoint(x: x + noise, y: y + noise)])
        }
        #expect(rig.events.isEmpty)
    }

    @Test func pullingAwayFromTheTopCancels() {
        let rig = Rig()
        rig.drag((0.3, 0.03), (0.6, 0.03))
        rig.drag((0.6, 0.03), (0.6, 0.4))
        rig.lift()
        #expect(rig.events.last == .dialCancelled(.top))
    }

    @Test func ordinaryUseIsIgnored() {
        let rig = Rig()
        let moves: [((CGFloat, CGFloat), (CGFloat, CGFloat))] = [
            ((0.5, 0.8), (0.5, 0.2)), // ortada dikey
            ((0.5, 0.5), (0.01, 0.5)), // kenara varan
            ((0.02, 0.5), (0.4, 0.45)), // kenardan içeri
            ((0.5, 0.03), (0.5, 0.6)), // üstten aşağı
            ((0.3, 0.03), (0.7, 0.4)), // üstten çapraz
            ((0.3, 0.03), (0.34, 0.03)), // kısa
            ((0.3, 0.15), (0.7, 0.15)), // şeridin altında
            ((0.1, 0.1), (0.9, 0.9)), // köşeden köşeye
        ]
        for (a, b) in moves {
            rig.drag(a, b)
            rig.lift()
        }
        for i in 0..<30 { // iki parmakla sayfa kaydırma
            let y = 0.8 - CGFloat(i) * 0.015
            rig.frame([CGPoint(x: 0.02, y: y), CGPoint(x: 0.2, y: y)])
        }
        rig.lift()
        rig.engine.isTyping = { true }
        rig.drag((0.02, 0.8), (0.02, 0.3))
        rig.lift()
        #expect(rig.events.isEmpty)
    }
}

@Suite("Kaydırarak iş yapma") struct SwipeTests {
    @Test func bottomFiresOnRelease() {
        let rig = Rig()
        rig.drag((0.1, 0.97), (0.9, 0.96))
        #expect(rig.fired.isEmpty) // parmak kalkmadan hiçbir şey olmaz
        rig.lift()
        #expect(rig.fired == [.swipe(.bottom, .forward)])
        rig.events = []
        rig.drag((0.99, 0.98), (0.1, 0.96)) // tam köşeden
        rig.lift()
        #expect(rig.fired == [.swipe(.bottom, .backward)])
    }

    @Test func everyStripCanRunActions() {
        let rig = Rig { config in
            for strip in Strip.allCases {
                config[strip] = StripConfig(mode: .actions, dial: .volume, forward: .init(.lockScreen), backward: .init(.darkMode))
            }
        }
        let moves: [(Trigger, (CGFloat, CGFloat), (CGFloat, CGFloat))] = [
            (.swipe(.left, .forward), (0.02, 0.8), (0.02, 0.1)), (.swipe(.left, .backward), (0.02, 0.2), (0.02, 0.9)),
            (.swipe(.right, .forward), (0.98, 0.8), (0.98, 0.1)), (.swipe(.right, .backward), (0.98, 0.2), (0.98, 0.9)),
            (.swipe(.top, .forward), (0.2, 0.03), (0.9, 0.03)), (.swipe(.top, .backward), (0.8, 0.03), (0.1, 0.03)),
            (.swipe(.bottom, .forward), (0.2, 0.97), (0.9, 0.97)), (.swipe(.bottom, .backward), (0.8, 0.97), (0.1, 0.97)),
        ]
        for (trigger, a, b) in moves {
            rig.events = []
            rig.drag(a, b)
            rig.lift()
            #expect(rig.fired == [trigger])
        }
    }

    @Test func incompleteBackwardPulledOrSecondFingerCancels() {
        let rig = Rig()
        rig.drag((0.9, 0.97), (0.4, 0.97)) // yarım
        rig.lift()
        rig.drag((0.9, 0.97), (0.1, 0.97)) // dolup geri dönen
        rig.drag((0.1, 0.97), (0.6, 0.97))
        rig.lift()
        rig.drag((0.9, 0.97), (0.1, 0.97)) // yukarı çekilen
        rig.drag((0.1, 0.97), (0.1, 0.6))
        rig.lift()
        rig.drag((0.9, 0.97), (0.1, 0.97)) // ikinci parmak
        rig.frame([CGPoint(x: 0.1, y: 0.97), CGPoint(x: 0.4, y: 0.5)])
        rig.lift()
        #expect(rig.fired.isEmpty)
        #expect(rig.events.filter { $0 == .triggerCancelled(.swipe(.bottom, .backward)) }.count == 4)
    }

    @Test func lostConnectionNeverFires() {
        let rig = Rig()
        rig.drag((0.9, 0.97), (0.1, 0.97))
        rig.engine.cancel()
        rig.lift()
        #expect(rig.fired.isEmpty)
        #expect(rig.events.last == .triggerCancelled(.swipe(.bottom, .backward)))
    }

    @Test func otherMovesNearTheBottomAreIgnored() {
        let rig = Rig()
        let moves: [((CGFloat, CGFloat), (CGFloat, CGFloat))] = [
            ((0.5, 0.97), (0.99, 0.97)), // ortadan başlayan
            ((0.2, 0.8), (0.9, 0.8)), // şeridin üstünde
            ((0.2, 0.97), (0.7, 0.4)), // çapraz imleç hareketi
            ((0.3, 0.97), (0.01, 0.97)), // ters yön
            ((0.2, 0.97), (0.3, 0.97)), // kısa
        ]
        for (a, b) in moves {
            rig.drag(a, b)
            rig.lift()
        }
        for _ in 0..<200 { rig.frame([CGPoint(x: 0.2, y: 0.97)]) } // dinlenen başparmak
        rig.drag((0.2, 0.97), (0.95, 0.97))
        rig.lift()
        #expect(rig.events.isEmpty)
    }

    @Test func offAndUnfinishedActionsNeverStart() {
        let rig = Rig { $0.bottom.forward = .init(.openURL, target: "  "); $0.bottom.backward = .init(.openApp); $0.left.mode = .off }
        rig.drag((0.1, 0.97), (0.9, 0.97))
        rig.lift()
        rig.drag((0.9, 0.97), (0.1, 0.97))
        rig.lift()
        rig.drag((0.02, 0.8), (0.02, 0.3))
        rig.lift()
        #expect(rig.events.isEmpty)
    }
}

@Suite("Köşeden daire") struct CircleTests {
    static let corners: [(CGFloat, CGFloat)] = [(0, 0), (1, 0), (0, 1), (1, 1)]

    @Test(arguments: [12.0, 18, 25, 32], Turn.allCases) func oneLapFiresFromEveryCorner(radius: Double, turn: Turn) {
        for corner in Self.corners {
            for (wobble, margin) in [(0, 0.02), (0.06, 0.02), (0, 0.004), (0.06, 0.008)] {
                let rig = Rig()
                rig.circle(corner: corner, radius: radius, turn: turn, wobble: wobble, margin: margin)
                #expect(rig.fired.isEmpty)
                rig.lift()
                #expect(rig.fired == [.circle(turn)], "köşe \(corner) yarıçap \(radius) yamukluk \(wobble) pay \(margin): \(rig.events.suffix(2))")
            }
        }
    }

    @Test func fastSlowAndExtraLapsCount() {
        for (steps, laps) in [(18, 1.0), (300, 1.0), (120, 2.0)] {
            let rig = Rig()
            rig.circle(corner: (0, 0), radius: 20, turn: .clockwise, laps: laps, steps: steps)
            rig.lift()
            #expect(rig.fired == [.circle(.clockwise)])
        }
    }

    @Test func halfLapDoesNotFire() {
        let rig = Rig()
        rig.circle(corner: (0, 0), radius: 20, turn: .clockwise, laps: 0.75)
        rig.lift()
        #expect(rig.fired.isEmpty)
    }

    @Test func circlesElsewhereAreJustThePointer() {
        let rig = Rig()
        for i in 0...120 { // ortada, imleç arar gibi iki tur
            let a = CGFloat(i) / 60 * 2 * .pi
            rig.frame([CGPoint(x: 0.5 + 0.15 * cos(a), y: 0.5 + 0.24 * sin(a))])
        }
        rig.lift()
        #expect(rig.events.isEmpty)
    }

    @Test func wigglingInACornerDoesNothing() {
        let rig = Rig()
        for _ in 0..<4 {
            rig.drag((0.08, 0.1), (0.2, 0.2), steps: 12)
            rig.drag((0.2, 0.2), (0.08, 0.1), steps: 12)
        }
        rig.lift()
        #expect(rig.events.isEmpty)
    }

    @Test func eachDirectionCanBeTurnedOff() {
        let rig = Rig { $0.counterclockwise = .init(.none) }
        rig.circle(corner: (0, 0), radius: 20, turn: .counterclockwise)
        rig.lift()
        #expect(rig.fired.isEmpty)
        rig.circle(corner: (0, 0), radius: 20, turn: .clockwise)
        rig.lift()
        #expect(rig.fired == [.circle(.clockwise)])
    }
}

@Suite("Ayarlar") struct ConfigTests {
    @Test func survivesRoundTrip() throws {
        var config = PanelConfig()
        config[.left] = StripConfig(mode: .actions, dial: .volume, forward: .init(.openURL, target: "youtube.com"), backward: .init(.setVolume, amount: 0.3))
        config[.clockwise] = ActionConfig(.openApp, target: "/Applications/Safari.app")
        #expect(try JSONDecoder().decode(PanelConfig.self, from: JSONEncoder().encode(config)) == config)
    }

    @Test func movesOldSettingsOver() throws {
        let old = Data(#"{"brightnessEnabled":true,"volumeEnabled":false,"brightnessSensitivity":0.6,"volumeSensitivity":1.2,"seekEnabled":true,"seekSensitivity":1.5,"quitAppsEnabled":true,"shutDownEnabled":false}"#.utf8)
        let config = try JSONDecoder().decode(PanelConfig.self, from: old)
        #expect(config.left == StripConfig(mode: .dial, dial: .brightness, sensitivity: 0.6))
        #expect(config.right.mode == .off)
        #expect(config.top.sensitivity == 1.5)
        #expect(config.bottom.forward.kind == .quitAllApps)
        #expect(config.bottom.backward.kind == .none)
        #expect(config.clockwise.kind == .lockScreen)
    }

    @Test func brokenPartsFallBackAlone() throws {
        let data = Data(#"{"left":{"mode":"uçur"},"clockwise":{"kind":"darkMode"},"counterclockwise":{"kind":"gelecekten"}}"#.utf8)
        let config = try JSONDecoder().decode(PanelConfig.self, from: data)
        #expect(config.left == PanelConfig().left)
        #expect(config.clockwise.kind == .darkMode)
        #expect(config.counterclockwise == PanelConfig().counterclockwise)
    }

    @Test func webAddressesAreCompleted() {
        func url(_ text: String) -> String? { ActionConfig(.openURL, target: text).url?.absoluteString }
        #expect(url("youtube.com") == "https://youtube.com")
        #expect(url(" http://ornek.com/a?b=1 ") == "http://ornek.com/a?b=1")
        #expect(url("localhost:3000") == "https://localhost:3000")
        #expect(url("mailto:a@b.co") == "mailto:a@b.co")
        #expect(url("spotify:track:1") == "spotify:track:1")
        #expect(url("merhaba dünya") == nil)
        #expect(url("youtube") == nil)
        #expect(url("") == nil)
    }

    @Test func travelBecomesTime() {
        #expect(Seek.target(from: 60, travel: 0.5, duration: 200) == 90)
        #expect(Seek.target(from: 10, travel: -1, duration: 200) == 0)
        #expect(Seek.target(from: 190, travel: 1, duration: 200) == 198)
        #expect(Seek.target(from: 0, travel: 1, duration: 7200) == 600)
        #expect(Seek.clock(245) == "4:05")
        #expect(Seek.clock(3729) == "1:02:09")
    }
}
