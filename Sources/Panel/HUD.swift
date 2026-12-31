import AppKit
import Observation
import PanelCore
import SwiftUI

@MainActor
@Observable
final class HUDModel {
    enum Content: Equatable {
        case level(Dial, Double, muted: Bool)
        case action(Trigger, ActionConfig, Double, String)
        case seek(from: Double, to: Double, duration: Double)
        case message(symbol: String, String)
    }
    var content = Content.level(.brightness, 0, muted: false)
    var expanded = false
    /// Çentiğin ölçüsü; çentiksiz ekranda nil.
    var notch: CGSize?
}

/// Kaydırırken çentikten açılan gösterge. Çentik yoksa aynı içerik ekranın
/// üstünde bir hap olarak belirir.
struct HUDView: View {
    let hud: HUDModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let windowSize = CGSize(width: 480, height: 120)
    private static let wing: CGFloat = 68
    private static let barHeight: CGFloat = 50

    var body: some View {
        let notch = hud.notch ?? CGSize(width: 180, height: 32)
        let hasNotch = hud.notch != nil
        let open = hud.expanded
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: hasNotch ? 0 : 24, bottomLeadingRadius: open ? 26 : 10,
            bottomTrailingRadius: open ? 26 : 10, topTrailingRadius: hasNotch ? 0 : 24, style: .continuous
        )

        VStack(spacing: 0) {
            HStack { header }
                .padding(.horizontal, 18)
                .frame(height: notch.height)
            bar
                .frame(height: 30)
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 16)
        }
        .foregroundStyle(.white)
        .frame(width: notch.width + 2 * Self.wing)
        .opacity(open ? 1 : 0)
        .frame(
            width: open ? notch.width + 2 * Self.wing : notch.width,
            height: open ? notch.height + Self.barHeight : (hasNotch ? notch.height : 0), alignment: .top
        )
        .background(.black)
        .clipShape(shape)
        .padding(.top, hasNotch ? 0 : 10)
        .frame(width: Self.windowSize.width, height: Self.windowSize.height, alignment: .top)
        .environment(\.colorScheme, .dark)
        .animation(reduceMotion ? nil : .spring(duration: 0.32, bounce: 0.2), value: hud.expanded)
    }

    @ViewBuilder private var header: some View {
        switch hud.content {
        case .level(let level, let value, let muted):
            Image(systemName: level.symbol(value, muted: muted))
                .font(.system(size: 16, weight: .semibold))
                .frame(width: 30, alignment: .leading)
            Spacer()
            Text("%\(Int((value * 100).rounded()))")
                .font(.system(size: 14, weight: .semibold).monospacedDigit())
        case .action(let trigger, let action, _, _):
            // Simge, parmağın gittiği uçta durur.
            let icon = ActionIcon(action: action, size: 17).foregroundStyle(action.kind.tint)
            if trigger.fillsFromLeading { Spacer(); icon } else { icon; Spacer() }
        case .seek(let from, let to, _):
            Image(systemName: to < from ? "backward.fill" : "forward.fill")
                .font(.system(size: 15, weight: .semibold))
            Spacer()
            Text((to < from ? "−" : "+") + Seek.clock(abs(to - from)))
                .font(.system(size: 14, weight: .semibold).monospacedDigit())
                .fixedSize()
        case .message(let symbol, _):
            Image(systemName: symbol).font(.system(size: 15, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
            Spacer()
        }
    }

    @ViewBuilder private var bar: some View {
        switch hud.content {
        case .level(.volume, let value, let muted): SoundBars(value: value).opacity(muted ? 0.35 : 1)
        case .level(_, let value, _): LightBar(value: value)
        case .action(let trigger, let action, let progress, let text):
            ActionBar(trigger: trigger, tint: action.kind.tint, progress: progress, text: text)
        case .seek(let from, let to, let duration): SeekBar(from: from, to: to, duration: duration)
        case .message(_, let text): Text(text).font(.system(size: 13, weight: .medium)).frame(maxHeight: .infinity)
        }
    }
}

private struct LightBar: View {
    let value: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Color.white.opacity(0.12)
                LinearGradient(colors: [Palette.light.opacity(0.62), Palette.light], startPoint: .leading, endPoint: .trailing)
                    .frame(width: geo.size.width * value)
            }
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .shadow(color: Palette.light.opacity(0.4 * value), radius: 10 * value)
        }
        .padding(.vertical, 2)
    }
}

private struct SoundBars: View {
    let value: Double

    var body: some View {
        Canvas { context, size in
            let count = 22
            let pitch = size.width / CGFloat(count)
            let thickness = pitch * 0.56
            for i in 0..<count {
                let t = CGFloat(i) / CGFloat(count - 1)
                let height = size.height * (0.3 + 0.7 * pow(t, 1.25))
                let bar = Path(
                    roundedRect: CGRect(
                        x: CGFloat(i) * pitch + (pitch - thickness) / 2, y: (size.height - height) / 2,
                        width: thickness, height: height
                    ),
                    cornerRadius: thickness / 2
                )
                context.fill(bar, with: .color(.white.opacity(0.14)))
                context.fill(bar, with: .color(Palette.sound.opacity(min(1, max(0, value * Double(count) - Double(i))))))
            }
        }
    }
}

/// Parmakla birlikte, parmağın gittiği yöne dolar.
private struct ActionBar: View {
    let trigger: Trigger
    let tint: Color
    let progress: Double
    let text: String

    var body: some View {
        GeometryReader { geo in
            let alignment: Alignment = trigger.fillsFromLeading ? .leading : .trailing
            let label = Text(text)
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
                .truncationMode(.middle)
                .padding(.horizontal, 10)
                .frame(width: geo.size.width, height: geo.size.height)
            ZStack(alignment: alignment) {
                Color.white.opacity(0.14)
                label
                // Dolan kısımda yazı koyulaşır, böylece her an okunur.
                ZStack {
                    tint
                    label.foregroundStyle(.black)
                }
                .frame(width: geo.size.width)
                .mask(alignment: alignment) { Rectangle().frame(width: geo.size.width * progress) }
            }
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }
}

/// İçeriğin tamamı: beyaz nokta gidilen yer, soluk çizgi başlanan yer.
private struct SeekBar: View {
    let from: Double
    let to: Double
    let duration: Double

    var body: some View {
        HStack(spacing: 10) {
            Text(Seek.clock(to))
            GeometryReader { geo in
                let x = geo.size.width * to / duration
                let origin = geo.size.width * from / duration
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.18)).frame(height: 6)
                    Capsule().fill(.white.opacity(0.55)).frame(width: min(x, origin), height: 6)
                    Capsule().fill(Palette.light).frame(width: abs(x - origin), height: 6).offset(x: min(x, origin))
                    Capsule().fill(.white.opacity(0.6)).frame(width: 2, height: 14).offset(x: origin - 1)
                    Circle().fill(.white).frame(width: 14, height: 14).offset(x: x - 7)
                }
                .frame(maxHeight: .infinity)
            }
            Text(Seek.clock(duration)).foregroundStyle(.white.opacity(0.6))
        }
        .font(.system(size: 13, weight: .semibold).monospacedDigit())
    }
}

// MARK: - Pencere

extension NSScreen {
    static var underCursor: NSScreen {
        screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? main ?? screens[0]
    }

    var notchSize: CGSize? {
        guard safeAreaInsets.top > 0, let left = auxiliaryTopLeftArea, let right = auxiliaryTopRightArea else { return nil }
        return CGSize(width: right.minX - left.maxX, height: safeAreaInsets.top)
    }
}

@MainActor
final class HUDWindow {
    private let hud = HUDModel()
    private let window = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    private var collapse: DispatchWorkItem?
    private var hide: DispatchWorkItem?

    init() {
        window.level = .screenSaver
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.ignoresMouseEvents = true
        window.animationBehavior = .none
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        let view = NSHostingView(rootView: HUDView(hud: hud))
        view.sizingOptions = []
        view.safeAreaRegions = []
        window.contentView = view
    }

    func show(_ content: HUDModel.Content) {
        collapse?.cancel()
        hide?.cancel()
        hud.content = content
        if !window.isVisible {
            let screen = NSScreen.underCursor
            let size = HUDView.windowSize
            hud.notch = screen.notchSize
            // Çentik tam ortada olmayabilir; ölçülen yerine hizala.
            let middle = screen.notchSize.map { screen.auxiliaryTopLeftArea!.maxX + $0.width / 2 } ?? screen.frame.midX
            window.setFrame(
                CGRect(x: middle - size.width / 2, y: screen.frame.maxY - size.height, width: size.width, height: size.height),
                display: true
            )
            window.orderFrontRegardless()
        }
        if !hud.expanded { DispatchQueue.main.async { self.hud.expanded = true } }
    }

    func dismiss(after delay: Double) {
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            hud.expanded = false
            let end = DispatchWorkItem { [weak self] in self?.window.orderOut(nil) }
            hide = end
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: end)
        }
        collapse?.cancel()
        collapse = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }
}
