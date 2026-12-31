import PanelCore
import ServiceManagement
import SwiftUI

/// Özelleştirilebilen hareketler.
enum Gesture: Hashable, CaseIterable {
    case strip(Strip), circle

    static let allCases: [Gesture] = [.strip(.left), .strip(.right), .strip(.top), .strip(.bottom), .circle]

    var title: String {
        switch self {
        case .strip(let strip): strip.title
        case .circle: "Köşeden daire"
        }
    }

    var symbol: String {
        switch self {
        case .strip(.left): "rectangle.leadinghalf.inset.filled"
        case .strip(.right): "rectangle.trailinghalf.inset.filled"
        case .strip(.top): "rectangle.tophalf.inset.filled"
        case .strip(.bottom): "rectangle.bottomhalf.inset.filled"
        case .circle: "arrow.triangle.2.circlepath"
        }
    }
}

/// Menü çubuğundan açılan panel: önce hareketlerin listesi, birine tıklayınca ayarları.
struct ControlsView: View {
    @Bindable var model: AppModel
    @State var open: Gesture?

    static let width: CGFloat = 360

    var body: some View {
        Group {
            if let open {
                GesturePage(model: model, gesture: open) { self.open = nil }
            } else {
                OverviewPage(model: model) { open = $0 }
            }
        }
        .padding(18)
        .frame(width: Self.width)
    }
}

// MARK: - Liste

private struct OverviewPage: View {
    @Bindable var model: AppModel
    let open: (Gesture) -> Void
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?
    @State private var confirmReset = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            PadMap(model: model, open: open)
            Text("Değiştirmek istediğin harekete tıkla.").font(.callout).foregroundStyle(.secondary)
            VStack(spacing: 2) {
                ForEach(Gesture.allCases, id: \.self) { gesture in
                    GestureRow(gesture: gesture, config: model.config) { open(gesture) }
                }
            }
            .padding(.horizontal, -8)
            if model.needsPermission { PermissionNote(model: model) }
            Divider()
            HStack {
                Toggle("Mac açılınca başlat", isOn: $launchAtLogin)
                    .toggleStyle(.checkbox)
                    .onChange(of: launchAtLogin) { _, on in setLaunchAtLogin(on) }
                Spacer()
                if model.config != PanelConfig() {
                    Button("Sıfırla…") { confirmReset = true }
                        .confirmationDialog("Bütün hareketler ilk hâline dönsün mü?", isPresented: $confirmReset) {
                            Button("Sıfırla", role: .destructive) { model.config = PanelConfig() }
                            Button("Vazgeç", role: .cancel) {}
                        }
                }
                Button("Çık") { NSApp.terminate(nil) }
            }
            if let loginError {
                Text(loginError).font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
        }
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

private struct GestureRow: View {
    let gesture: Gesture
    let config: PanelConfig
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: gesture.symbol).font(.system(size: 15, weight: .medium)).frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(gesture.title).fontWeight(.medium)
                    summary.font(.callout).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(.primary.opacity(hovering ? 0.08 : 0), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }

    @ViewBuilder private var summary: some View {
        switch gesture {
        case .strip(let strip):
            let item = config[strip]
            switch item.mode {
            case .off: Text("Kapalı")
            case .dial: Text(item.dial.title)
            case .actions: pair(strip.arrow(.forward), item.forward, strip.arrow(.backward), item.backward)
            }
        case .circle:
            pair(Turn.clockwise.symbol, config.clockwise, Turn.counterclockwise.symbol, config.counterclockwise)
        }
    }

    private func pair(_ a: String, _ first: ActionConfig, _ b: String, _ second: ActionConfig) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Label(first.title, systemImage: a)
            Label(second.title, systemImage: b)
        }
        .labelStyle(TightLabel())
    }
}

private struct TightLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) {
            configuration.icon.font(.system(size: 10, weight: .bold)).frame(width: 12)
            configuration.title
        }
    }
}

// MARK: - Bir hareketin ayarları

private struct GesturePage: View {
    @Bindable var model: AppModel
    let gesture: Gesture
    let back: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Button(action: back) {
                    Image(systemName: "chevron.left").font(.system(size: 14, weight: .semibold)).frame(width: 26, height: 26).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Geri")
                Text(gesture.title).font(.title3.weight(.semibold))
                Spacer()
                if isChanged { Button("Varsayılana dön", action: reset).controlSize(.small) }
            }
            switch gesture {
            case .strip(let strip): stripSettings(strip)
            case .circle: circleSettings
            }
        }
    }

    private var isChanged: Bool {
        let standard = PanelConfig()
        switch gesture {
        case .strip(let strip): return model.config[strip] != standard[strip]
        case .circle: return Turn.allCases.contains { model.config[$0] != standard[$0] }
        }
    }

    private func reset() {
        let standard = PanelConfig()
        switch gesture {
        case .strip(let strip): model.config[strip] = standard[strip]
        case .circle: for turn in Turn.allCases { model.config[turn] = standard[turn] }
        }
    }

    @ViewBuilder private func stripSettings(_ strip: Strip) -> some View {
        let item = $model.config[strip]
        Picker("Mod", selection: item.mode) {
            Text("Kaydırarak ayarla").tag(StripConfig.Mode.dial)
            Text("İşlem yap").tag(StripConfig.Mode.actions)
            Text("Kapalı").tag(StripConfig.Mode.off)
        }
        .pickerStyle(.segmented)
        .labelsHidden()

        switch item.wrappedValue.mode {
        case .dial:
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Dial.allCases, id: \.self) { dial in
                    DialRow(dial: dial, chosen: item.wrappedValue.dial == dial) { item.wrappedValue.dial = dial }
                }
            }
            HStack(spacing: 10) {
                Text("Hassasiyet")
                Slider(
                    value: Binding(get: { item.wrappedValue.sensitivity }, set: { item.wrappedValue.sensitivity = ($0 * 10).rounded() / 10 }),
                    in: 0.3...3
                )
                .accessibilityLabel("Hassasiyet")
                Text("\(item.wrappedValue.sensitivity.formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "tr_TR"))))×")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: 36, alignment: .trailing)
            }
            Hint(strip.isVertical ? "Kenardan başlat, yukarı aşağı kaydır." : "Kenardan başlat, sağa sola kaydır.")
        case .actions:
            ForEach(Direction.allCases, id: \.self) { direction in
                ActionEditor(model: model, title: strip.title(direction), symbol: strip.arrow(direction), action: item[direction])
            }
            Hint("Şeridin bir ucundan başlat, yarısından fazlasını geç. Çubuk dolunca bırak.")
        case .off:
            Hint("Bu şerit hiçbir şey yapmaz.")
        }
    }

    @ViewBuilder private var circleSettings: some View {
        ForEach(Turn.allCases, id: \.self) { turn in
            ActionEditor(model: model, title: turn.title, symbol: turn.symbol, action: $model.config[turn])
        }
        Hint("Parmağını trackpad'in bir köşesinden başlatıp tam bir tur çiz, sonra bırak.")
    }
}

private struct Hint: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}

private struct DialRow: View {
    let dial: Dial
    let chosen: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: dial.symbol).font(.system(size: 14, weight: .medium)).frame(width: 24)
                Text(dial.title)
                Spacer()
                if chosen { Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(Color.accentColor) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

// MARK: - İşlem seçimi

private struct ActionEditor: View {
    let model: AppModel
    let title: String
    let symbol: String
    @Binding var action: ActionConfig
    @State private var shortcuts: [String]?
    @State private var apps: [InstalledApp] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: symbol).fontWeight(.medium)
            Picker(title, selection: Binding(get: { action.kind }, set: choose)) {
                Label(ActionKind.none.title, systemImage: ActionKind.none.symbol).tag(ActionKind.none)
                ForEach(ActionKind.groups, id: \.title) { group in
                    Section(group.title) {
                        ForEach(group.kinds, id: \.self) { Label($0.title, systemImage: $0.symbol).tag($0) }
                    }
                }
            }
            .labelsHidden()
            details
            if action.kind.needsLoginWindow, model.permission != .granted { PermissionNote(model: model) }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .task(id: action.kind) {
            switch action.kind.need {
            case .shortcut: shortcuts = await Self.loadShortcuts()
            case .app: apps = await InstalledApp.all()
            default: break
            }
        }
    }

    @ViewBuilder private var details: some View {
        switch action.kind.need {
        case .nothing:
            EmptyView()
        case .app:
            Picker("Uygulama", selection: Binding(get: { action.target }, set: { $0 == Self.elsewhere ? pick(action.kind) : (action.target = $0) })) {
                Text("Uygulama seç").tag(String?.none)
                // Liste gelene kadar ya da uygulama başka yerdeyse seçili ad kaybolmasın.
                if let target = action.target, !apps.contains(where: { $0.path == target }) {
                    AppLabel(path: target, name: InstalledApp.name(of: target)).tag(Optional(target))
                }
                ForEach(apps) { AppLabel(path: $0.path, name: $0.name).tag(Optional($0.path)) }
                Divider()
                Text("Başka yerden seç…").tag(Optional(Self.elsewhere))
            }
            .labelsHidden()
        case .file:
            HStack(spacing: 8) {
                ActionIcon(action: action, size: 15)
                Text(action.targetName ?? "Seçilmedi").lineLimit(1).truncationMode(.middle)
                Spacer()
                Button("Değiştir…") { pick(action.kind) }
            }
        case .url:
            TextField("Adres", text: Binding(get: { action.target ?? "" }, set: { action.target = $0 }), prompt: Text("youtube.com"))
                .textFieldStyle(.roundedBorder)
                .labelsHidden()
            if action.target?.isEmpty == false, action.url == nil {
                Text("Bu bir web adresine benzemiyor.").font(.callout).foregroundStyle(.orange)
            }
        case .shortcut:
            if shortcuts?.isEmpty == true {
                Text("Henüz kestirmen yok.").foregroundStyle(.secondary)
            } else {
                Picker("Kestirme", selection: $action.target) {
                    Text("Kestirme seç").tag(String?.none)
                    // Liste gelene kadar ya da kestirme silinmişse seçili ad kaybolmasın.
                    ForEach(names, id: \.self) { Text($0).tag(Optional($0)) }
                }
                .labelsHidden()
            }
            HStack(alignment: .firstTextBaseline) {
                Hint("Wi-Fi, Bluetooth, Odak gibi ayarlar için Kestirmeler'de bir kestirme yapıp burada seç.")
                Spacer()
                Button("Kestirmeler") { NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Shortcuts.app")) }
            }
        case .amount:
            let amount = action.amount ?? ActionConfig.defaultAmount
            HStack(spacing: 10) {
                Slider(value: Binding(get: { amount }, set: { action.amount = ($0 * 20).rounded() / 20 }), in: 0...1)
                    .accessibilityLabel("Değer")
                Text("%\(Int((amount * 100).rounded()))").monospacedDigit().foregroundStyle(.secondary).frame(width: 42, alignment: .trailing)
            }
        }
    }

    private var names: [String] {
        let all = shortcuts ?? []
        guard let target = action.target, !all.contains(target) else { return all }
        return [target] + all
    }

    private func choose(_ kind: ActionKind) {
        guard kind != action.kind else { return }
        switch kind.need {
        case .app where action.kind.need == .app: action.kind = kind // Aç ↔ kapat: aynı uygulama kalsın.
        case .file: pick(kind)
        case .amount: action = ActionConfig(kind, amount: ActionConfig.defaultAmount)
        default: action = ActionConfig(kind)
        }
    }

    private static let elsewhere = "…"

    /// Vazgeçilirse eski işlem olduğu gibi kalır.
    private func pick(_ kind: ActionKind) {
        guard !model.isPicking else { return }
        let panel = NSOpenPanel()
        if kind.need == .app {
            panel.directoryURL = URL(fileURLWithPath: "/Applications")
            panel.allowedContentTypes = [.application]
            panel.message = kind == .openApp ? "Hangi uygulama açılsın?" : "Hangi uygulama kapatılsın?"
        } else {
            panel.canChooseDirectories = true
            panel.message = "Hangi dosya veya klasör açılsın?"
        }
        panel.prompt = "Seç"
        panel.level = .popUpMenu // Ayar panelinin arkasında kalmasın.
        model.isPicking = true
        panel.begin { response in
            if response == .OK, let url = panel.url { action = ActionConfig(kind, target: url.path) }
            // Pencereyi kapatan tıklama ayar panelini de kapatmasın.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { model.isPicking = false }
        }
    }

    private nonisolated static func loadShortcuts() async -> [String] {
        await Task.detached {
            let process = Process()
            let pipe = Pipe()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
            process.arguments = ["list"]
            process.standardOutput = pipe
            process.standardError = FileHandle.nullDevice
            guard (try? process.run()) != nil else { return [] }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            return String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init)
        }.value
    }
}

private struct AppLabel: View {
    let path: String
    let name: String

    var body: some View {
        Label { Text(name) } icon: { Image(nsImage: icon) }
    }

    /// Menüler simgeyi kendi boyutunda çizer.
    private var icon: NSImage {
        let icon = NSWorkspace.shared.icon(forFile: path)
        icon.size = NSSize(width: 16, height: 16)
        return icon
    }
}

private struct PermissionNote: View {
    let model: AppModel

    var body: some View {
        let denied = model.permission == .denied
        HStack(alignment: .firstTextBaseline) {
            Hint(denied ? "Otomasyon ayarlarında Panel'e loginwindow iznini aç." : "Mac'i kapatmak için macOS bir kez onay ister.")
            Spacer()
            Button(denied ? "Ayarları aç" : "İzin ver") {
                if denied {
                    LoginWindow.openSystemSettings()
                } else {
                    Task { model.permission = await LoginWindow.requestPermission() }
                }
            }
        }
    }
}

// MARK: - Harita

/// Trackpad'in küçük ikizi: hareketler gerçek yerinde ve tıklanabilir, parmaklar canlı.
private struct PadMap: View {
    let model: AppModel
    let open: (Gesture) -> Void

    var body: some View {
        let width = ControlsView.width - 36
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        ZStack {
            shape.fill(LinearGradient(colors: [Color(hex: 0x26282B), Palette.base], startPoint: .top, endPoint: .bottom))
            VStack(spacing: 8) {
                horizontal(.top)
                HStack(spacing: 6) {
                    vertical(.left)
                    circle
                    vertical(.right)
                }
                horizontal(.bottom)
            }
            .padding(9)
            fingers
        }
        .frame(width: width, height: width * Pad.aspect)
        .clipShape(shape)
        .overlay { shape.strokeBorder(.white.opacity(0.14), lineWidth: 1) }
        .environment(\.colorScheme, .dark)
    }

    private func zone(_ gesture: Gesture, @ViewBuilder content: () -> some View) -> some View {
        Button { open(gesture) } label: { content().contentShape(Rectangle()) }
            .buttonStyle(.plain)
            .accessibilityLabel(gesture.title)
    }

    private func horizontal(_ strip: Strip) -> some View {
        let item = model.config[strip]
        return zone(.strip(strip)) {
            HStack(spacing: 8) {
                switch item.mode {
                case .off:
                    chip(tint: .white, dimmed: true) { Text("Kapalı") }
                case .dial:
                    chip(tint: .white) {
                        Image(systemName: item.dial == .seek ? "backward.fill" : "minus")
                        Spacer()
                        Text(item.dial.title)
                        Spacer()
                        Image(systemName: item.dial == .seek ? "forward.fill" : "plus")
                    }
                case .actions:
                    // Her etiket, hareketin başladığı uçta durur.
                    chip(tint: item.forward.kind.tint, dimmed: !item.forward.isReady) {
                        Text(item.forward.title)
                        Image(systemName: "arrow.right")
                    }
                    chip(tint: item.backward.kind.tint, dimmed: !item.backward.isReady) {
                        Image(systemName: "arrow.left")
                        Text(item.backward.title)
                    }
                }
            }
        }
    }

    private func chip(tint: Color, dimmed: Bool = false, @ViewBuilder content: () -> some View) -> some View {
        HStack(spacing: 5) { content() }
            .font(.system(size: 11, weight: .semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .foregroundStyle(tint.opacity(0.9))
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity)
            .frame(height: 24)
            .background(tint.opacity(0.13), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .opacity(dimmed ? 0.4 : 1)
    }

    private func vertical(_ strip: Strip) -> some View {
        let item = model.config[strip]
        let level = item.mode == .dial ? model.levels[item.dial] : nil
        let bar = GeometryReader { geo in
            ZStack(alignment: .bottom) {
                Color.white.opacity(0.12)
                if let level { item.dial.tint.frame(height: geo.size.height * level) }
            }
            .clipShape(Capsule())
        }
        .frame(width: 11)
        let icons = VStack {
            switch item.mode {
            case .off:
                Image(systemName: "nosign")
            case .dial:
                Image(systemName: item.dial.symbol(level ?? 1, muted: item.dial == .volume && model.muted))
            case .actions:
                ActionIcon(action: item.forward, size: 13).opacity(item.forward.isReady ? 1 : 0.4)
                Spacer()
                ActionIcon(action: item.backward, size: 13).opacity(item.backward.isReady ? 1 : 0.4)
            }
        }
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(.white.opacity(0.75))
        .frame(width: 24)
        .padding(.vertical, 4)

        return zone(.strip(strip)) {
            HStack(spacing: 4) {
                if strip == .left { bar; icons } else { icons; bar }
            }
            .opacity(item.mode == .off ? 0.4 : 1)
        }
    }

    private var circle: some View {
        zone(.circle) {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Turn.allCases, id: \.self) { turn in
                    let action = model.config[turn]
                    HStack(spacing: 6) {
                        Image(systemName: turn.symbol).frame(width: 16)
                        Text(action.title).lineLimit(1)
                    }
                    .foregroundStyle(action.kind.tint.opacity(action.isReady ? 0.85 : 0.35))
                }
            }
            .font(.system(size: 11, weight: .semibold))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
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
        .allowsHitTesting(false)
    }
}
