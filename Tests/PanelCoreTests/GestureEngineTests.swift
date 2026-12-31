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

    /// Gerçek parmak gibi: konarken biraz yuvarlanır, dururken titrer.
    func hold(_ x: CGFloat, _ y: CGFloat, for seconds: Double, roll: CGFloat = 0.012) {
        let inward: CGFloat = y < 0.5 ? 1 : -1
        for i in 0..<Int(seconds * 100) {
            let settle = roll * max(0, 1 - CGFloat(i) / 6)
            let noise: CGFloat = i % 2 == 0 ? 0.0015 : -0.0015
            frame([CGPoint(x: x + noise, y: y + noise + settle * inward / Pad.aspect)])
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

@Suite("Köşede basılı tutma") struct HoldTests {
    static let corners: [(Corner, CGFloat, CGFloat)] = [
        (.topLeft, 0.04, 0.06), (.topRight, 0.96, 0.06), (.bottomLeft, 0.04, 0.94), (.bottomRight, 0.96, 0.94),
    ]
    private static func all(_ kind: ActionKind = .darkMode) -> Rig {
        Rig { config in for corner in Corner.allCases { config[corner] = .init(kind) } }
    }

    @Test(arguments: Corner.allCases) func firesWhileTheFingerIsStillDown(corner: Corner) {
        let (_, x, y) = Self.corners.first { $0.0 == corner }!
        for (dx, dy) in [(0.0, 0.0), (-0.035, 0.0), (0.0, -0.05), (0.06, 0.08)] { // tam dip, orta, iç sınır
            let rig = Self.all()
            let inX = x < 0.5 ? x + dx : x - dx, inY = y < 0.5 ? y + dy : y - dy
            rig.hold(inX, inY, for: 0.45)
            #expect(rig.fired.isEmpty)
            rig.hold(inX, inY, for: 0.2, roll: 0)
            #expect(rig.fired == [.hold(corner)], "\(inX) \(inY)")
            rig.hold(inX, inY, for: 3, roll: 0) // tutmaya devam etmek ikinci kez çalıştırmaz
            rig.lift()
            #expect(rig.fired.count == 1)
        }
    }

    @Test func tapsShowNothing() {
        let rig = Self.all()
        for (_, x, y) in Self.corners { rig.hold(x, y, for: 0.12); rig.lift() }
        #expect(rig.events.isEmpty)
    }

    @Test func liftingEarlyMovingAwayOrASecondFingerCancels() {
        let rig = Self.all()
        rig.hold(0.04, 0.06, for: 0.4)
        rig.lift()
        rig.hold(0.04, 0.06, for: 0.4)
        rig.drag((0.04, 0.06), (0.3, 0.4), steps: 20)
        rig.lift()
        rig.hold(0.04, 0.06, for: 0.4)
        rig.frame([CGPoint(x: 0.04, y: 0.06), CGPoint(x: 0.4, y: 0.5)])
        rig.lift()
        rig.hold(0.04, 0.06, for: 0.4)
        rig.engine.cancel()
        rig.lift()
        #expect(rig.fired.isEmpty)
        #expect(rig.events.filter { $0 == .triggerCancelled(.hold(.topLeft)) }.count == 4)
    }

    @Test func slidingFromACornerIsAStripMove() {
        for steps in [10, 50, 200] { // hızlı ve yavaş: basılı tutma göstergesi araya girmez
            let rig = Self.all()
            rig.drag((0.02, 0.04), (0.025, 0.6), steps: steps)
            rig.lift()
            #expect(rig.events.first == .dialBegan(.left))
            #expect(rig.events.last == .dialEnded(.left))
            #expect(rig.fired.isEmpty)
        }
        let rig = Self.all() // kısa bekleyip kaydırma
        rig.hold(0.02, 0.05, for: 0.3)
        rig.drag((0.02, 0.05), (0.02, 0.6))
        rig.lift()
        #expect(rig.events.contains(.dialBegan(.left)))
        #expect(rig.fired.isEmpty)
    }

    @Test func pointerMovesThroughCornersAreIgnored() {
        let rig = Self.all()
        rig.drag((0.08, 0.1), (0.7, 0.7))
        rig.lift()
        rig.drag((0.5, 0.5), (0.04, 0.05)) // köşeye varıp orada beklemek
        rig.hold(0.04, 0.05, for: 2, roll: 0)
        rig.lift()
        rig.hold(0.2, 0.06, for: 2) // köşenin dışında
        rig.lift()
        rig.engine.isTyping = { true }
        rig.hold(0.04, 0.94, for: 2)
        rig.lift()
        #expect(rig.events.isEmpty)
    }

    @Test(arguments: [60, 150]) func driftingSlowlyInACornerNeverFires(steps: Int) {
        let rig = Self.all()
        rig.drag((0.05, 0.08), (0.09, 0.14), steps: steps)
        rig.lift()
        #expect(rig.fired.isEmpty)
    }

    @Test func timeIsAdjustableAndDrasticActionsTakeLonger() {
        let slow = Rig { $0.holdTime = 1 }
        slow.hold(0.04, 0.06, for: 0.9)
        #expect(slow.fired.isEmpty)
        slow.hold(0.04, 0.06, for: 0.3, roll: 0)
        #expect(slow.fired == [.hold(.topLeft)])

        let drastic = Self.all(.shutDown)
        drastic.hold(0.04, 0.94, for: 1.4)
        #expect(drastic.fired.isEmpty)
        drastic.hold(0.04, 0.94, for: 0.3, roll: 0)
        #expect(drastic.fired == [.hold(.bottomLeft)])
    }

    @Test func bottomCornersStartEmpty() {
        let rig = Rig()
        rig.hold(0.04, 0.94, for: 2)
        rig.lift()
        rig.hold(0.96, 0.94, for: 2)
        rig.lift()
        #expect(rig.events.isEmpty)
    }
}

@Suite("Ayarlar") struct ConfigTests {
    @Test func survivesRoundTrip() throws {
        var config = PanelConfig()
        config[.left] = StripConfig(mode: .actions, dial: .volume, forward: .init(.openURL, target: "youtube.com"), backward: .init(.setVolume, amount: 0.3))
        config[.bottomRight] = ActionConfig(.openApp, target: "/Applications/Safari.app")
        config.holdTime = 0.8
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
        #expect(config.topLeft.kind == .lockScreen)
    }

    @Test func brokenPartsFallBackAlone() throws {
        let data = Data(#"{"left":{"mode":"uçur"},"clockwise":{"kind":"darkMode"},"counterclockwise":{"kind":"gelecekten"}}"#.utf8)
        let config = try JSONDecoder().decode(PanelConfig.self, from: data)
        #expect(config.left == PanelConfig().left)
        #expect(config.topLeft.kind == .darkMode) // 1.2'deki dairenin işi köşeye geçer
        #expect(config.topRight == PanelConfig().topRight)
        #expect(config.holdTime == 0.5)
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
