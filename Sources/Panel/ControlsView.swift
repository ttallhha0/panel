import PanelCore
import ServiceManagement
import SwiftUI

/// Menü çubuğundan açılan küçük ayar paneli.
struct ControlsView: View {
    @Bindable var model: AppModel
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    static let width: CGFloat = 340

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            PadMap(model: model)

            LevelRow(
                title: "Parlaklık", hint: "Sol şerit", symbol: "sun.max.fill",
                enabled: $model.config.brightnessEnabled, sensitivity: $model.config.brightnessSensitivity
            )
            LevelRow(
                title: "Ses", hint: "Sağ şerit", symbol: "speaker.wave.2.fill",
                enabled: $model.config.volumeEnabled, sensitivity: $model.config.volumeSensitivity
            )
            Divider()
            SwitchRow(title: "Uygulamaları kapat", hint: "Alt şerit, soldan sağa", symbol: "xmark.square.fill", isOn: $model.config.quitAppsEnabled)
            VStack(alignment: .leading, spacing: 8) {
                SwitchRow(title: "Mac'i kapat", hint: "Alt şerit, sağdan sola", symbol: "power", isOn: $model.config.shutDownEnabled)
                if model.config.shutDownEnabled, model.shutDownPermission != .granted { permissionNote }
            }
            Divider()
            HStack {
                Toggle("Mac açılınca başlat", isOn: $launchAtLogin)
                    .toggleStyle(.checkbox)
                    .onChange(of: launchAtLogin) { _, on in setLaunchAtLogin(on) }
                Spacer()
                Button("Çık") { NSApp.terminate(nil) }
            }
            if let loginError {
                Text(loginError).font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(18)
        .frame(width: Self.width)
    }

    private var permissionNote: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(model.shutDownPermission == .denied
                ? "Otomasyon ayarlarında Panel'e loginwindow iznini aç."
                : "macOS bunun için bir kez onay ister.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button(model.shutDownPermission == .denied ? "Ayarları aç" : "İzin ver") {
                if model.shutDownPermission == .denied {
                    ShutDown.openSystemSettings()
                } else {
                    Task { model.shutDownPermission = await ShutDown.requestPermission() }
                }
            }
        }
        .padding(.leading, 32)
    }

    private func setLaunchAtLogin(_ on: Bool) {
        guard on != (SMAppService.mainApp.status == .enabled) else { return }
        do {
            try on ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
            loginError = nil
        } catch {
            loginError = "Ayarlanamadı: \(error.localizedDescription)"
            launchAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}

private struct SwitchRow: View {
    let title: String
    let hint: String
    let symbol: String
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 15, weight: .medium)).frame(width: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).fontWeight(.medium)
                Text(hint).font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            Toggle(title, isOn: $isOn).labelsHidden().toggleStyle(.switch).controlSize(.small)
        }
    }
}

private struct LevelRow: View {
    let title: String
    let hint: String
    let symbol: String
    @Binding var enabled: Bool
    @Binding var sensitivity: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            SwitchRow(title: title, hint: hint, symbol: symbol, isOn: $enabled)
            HStack(spacing: 10) {
                Text("Hassasiyet").foregroundStyle(.secondary)
                Slider(value: Binding(get: { sensitivity }, set: { sensitivity = ($0 * 10).rounded() / 10 }), in: 0.3...3)
                    .accessibilityLabel("\(title) hassasiyeti")
                Text("\(sensitivity.formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "tr_TR"))))×")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: 36, alignment: .trailing)
            }
            .font(.callout)
            .padding(.leading, 32)
            .disabled(!enabled)
        }
    }
}

// MARK: - Harita

/// Trackpad'in küçük ikizi: şeritler gerçek yerinde, parmaklar canlı.
private struct PadMap: View {
    let model: AppModel

    var body: some View {
        let width = ControlsView.width - 36
        let height = width * Pad.aspect
        let config = model.config
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        ZStack {
            shape.fill(LinearGradient(colors: [Color(hex: 0x26282B), Palette.base], startPoint: .top, endPoint: .bottom))
            HStack {
                strip(.brightness, on: config.brightnessEnabled)
                Spacer()
                strip(.volume, on: config.volumeEnabled)
            }
            .padding(.horizontal, 9)
            .padding(.top, 14)
            .padding(.bottom, 44)
            VStack {
                Spacer()
                // Her etiket, hareketin başladığı uçta durur.
                HStack(spacing: 8) {
                    direction(.quitApps, on: config.quitAppsEnabled)
                    direction(.shutDown, on: config.shutDownEnabled)
                }
                .padding(9)
            }
            fingers
        }
        .frame(width: width, height: height)
        .clipShape(shape)
        .overlay { shape.strokeBorder(.white.opacity(0.14), lineWidth: 1) }
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Trackpad haritası")
    }

    private func strip(_ level: Level, on: Bool) -> some View {
        let value = model.levels[level] ?? 0
        return GeometryReader { geo in
            ZStack(alignment: .bottom) {
                Color.white.opacity(0.1)
                level.tint.frame(height: geo.size.height * value)
            }
            .clipShape(Capsule())
        }
        .frame(width: 11)
        .overlay(alignment: level == .brightness ? .trailing : .leading) {
            Image(systemName: level.symbol(value, muted: level == .volume && model.muted))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.7))
                .frame(width: 22)
                .offset(x: level == .brightness ? 28 : -28)
        }
        .opacity(on ? 1 : 0.25)
    }

    private func direction(_ action: SwipeAction, on: Bool) -> some View {
        HStack(spacing: 5) {
            if action == .shutDown { Image(systemName: "arrow.left") }
            Text(action.title)
            if action == .quitApps { Image(systemName: "arrow.right") }
        }
        .font(.system(size: 11, weight: .semibold))
        .foregroundStyle(action.tint)
        .frame(maxWidth: .infinity)
        .frame(height: 24)
        .background(action.tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .opacity(on ? 1 : 0.25)
    }

    private var fingers: some View {
        let contacts = model.contacts
        return Canvas { context, size in
            for contact in contacts {
                let major = min(30, max(15, contact.major * 2.1))
                let minor = min(26, max(13, contact.minor * 2.1))
                var layer = context
                layer.translateBy(x: contact.position.x * size.width, y: contact.position.y * size.height)
                layer.rotate(by: .radians(-contact.angle))
                let oval = Path(ellipseIn: CGRect(x: -major / 2, y: -minor / 2, width: major, height: minor))
                layer.fill(oval, with: .color(.white.opacity(0.3)))
                layer.stroke(oval, with: .color(.white), lineWidth: 1.5)
            }
        }
    }
}
