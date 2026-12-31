import PanelCore
import ServiceManagement
import SwiftUI

/// Özelleştirilebilen hareketler.
enum Gesture: Hashable, CaseIterable {
    case strip(Strip), corners

    static let allCases: [Gesture] = [.strip(.left), .strip(.right), .strip(.top), .strip(.bottom), .corners]

    var title: String {
        switch self {
        case .strip(let strip): strip.title
        case .corners: t("Köşede basılı tutma", "Hold in a corner")
        }
    }

    var symbol: String {
        switch self {
        case .strip(.left): "rectangle.leadinghalf.inset.filled"
        case .strip(.right): "rectangle.trailinghalf.inset.filled"
        case .strip(.top): "rectangle.tophalf.inset.filled"
        case .strip(.bottom): "rectangle.bottomhalf.inset.filled"
        case .corners: "arrow.up.left.and.arrow.down.right"
        }
    }
}

/// Menü çubuğundan açılan panel: önce hareketlerin listesi, birine tıklayınca ayarları.
struct ControlsView: View {
    @Bindable var model: AppModel
    @State var open: Gesture?
    @State var hotkey: UUID?
    static let width: CGFloat = 360

    var body: some View {
        Group {
            if let open {
                GesturePage(model: model, gesture: open) { self.open = nil }
            } else if let hotkey {
                HotkeyPage(model: model, id: hotkey) {
                    self.hotkey = nil
                    model.recorder.stop()
                    model.tools.hotkeys.removeAll(where: \.isEmpty) // Eklenip hiç doldurulmayanlar.
                    model.showsHotkeys = true // Eklenen ya da değişen kısayol dönünce görünsün.
                }
            } else {
                OverviewPage(model: model, open: { open = $0 }, openHotkey: { hotkey = $0 })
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
    let openHotkey: (UUID) -> Void
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?
    @State private var confirmReset = false
    @State private var toolsHeight: CGFloat = 600
    @Bindable private var localization = Localization.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Picker(t("Bölüm", "Section"), selection: $model.tab) {
                    Text(t("Hareketler", "Gestures")).tag(AppModel.Tab.gestures)
                    Text(t("Araçlar", "Tools")).tag(AppModel.Tab.tools)
                }
                .pickerStyle(.segmented)
                .fixedSize()
                Spacer()
                Picker("Dil / Language", selection: $localization.language) {
                    ForEach(Language.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .fixedSize()
            }
            .labelsHidden()
            if model.tab == .gestures {
                gestures
            } else {
                // Küçük ekranda sığmayan kısım kayar; alttaki düğmeler hep görünür.
                ScrollView {
                    ToolsPage(model: model, openHotkey: openHotkey).onGeometryChange(for: CGFloat.self) { $0.size.height } action: { toolsHeight = $0 }
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: min(toolsHeight, Self.tallest))
            }
            Divider()
            footer
        }
    }

    private static var tallest: CGFloat { (NSScreen.main?.visibleFrame.height ?? 900) - 160 }

    @ViewBuilder private var gestures: some View {
        PadMap(model: model, open: open)
        Text(t("Değiştirmek istediğin harekete tıkla.", "Click a gesture to change it.")).font(.callout).foregroundStyle(.secondary)
        VStack(spacing: 2) {
            ForEach(Gesture.allCases, id: \.self) { gesture in
                GestureRow(gesture: gesture, config: model.config) { open(gesture) }
            }
        }
        .padding(.horizontal, -8)
        if model.needsPermission { PermissionNote(model: model) }
    }

    @ViewBuilder private var footer: some View {
        HStack {
            Toggle(t("Mac açılınca başlat", "Open at login"), isOn: $launchAtLogin)
                .toggleStyle(.checkbox)
                .onChange(of: launchAtLogin) { _, on in setLaunchAtLogin(on) }
            Spacer()
            if model.tab == .gestures, model.config != PanelConfig() {
                Button(t("Sıfırla…", "Reset…")) { confirmReset = true }
                    .confirmationDialog(t("Bütün hareketler ilk hâline dönsün mü?", "Reset all gestures to their defaults?"), isPresented: $confirmReset) {
                        Button(t("Sıfırla", "Reset"), role: .destructive) { model.config = PanelConfig() }
                        Button(t("Vazgeç", "Cancel"), role: .cancel) {}
                    }
            }
            Button(t("Çık", "Quit")) { NSApp.terminate(nil) }
        }
        if let loginError {
            Text(loginError).font(.callout).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func setLaunchAtLogin(_ on: Bool) {
        guard on != (SMAppService.mainApp.status == .enabled) else { return }
        do {
            try on ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
            loginError = nil
        } catch {
            loginError = t("Ayarlanamadı: \(error.localizedDescription)", "Couldn't change it: \(error.localizedDescription)")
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
            case .off: Text(t("Kapalı", "Off"))
            case .dial: Text(item.dial.title)
            case .actions: pair(strip.arrow(.forward), item.forward, strip.arrow(.backward), item.backward)
            }
        case .corners:
            let used = Corner.allCases.filter { config[$0].kind != .none }
            if used.isEmpty {
                Text(t("Kapalı", "Off"))
            } else {
                VStack(alignment: .leading, spacing: 1) {
                    ForEach(used, id: \.self) { Label(config[$0].title, systemImage: $0.symbol) }
                }
                .labelStyle(TightLabel())
            }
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
            PageHeader(title: gesture.title, back: back) {
                if isChanged { Button(t("Varsayılana dön", "Restore default"), action: reset).controlSize(.small) }
            }
            switch gesture {
            case .strip(let strip): stripSettings(strip)
            case .corners: cornerSettings
            }
        }
    }

    private var isChanged: Bool {
        let standard = PanelConfig()
        switch gesture {
        case .strip(let strip): return model.config[strip] != standard[strip]
        case .corners: return model.config.holdTime != standard.holdTime || Corner.allCases.contains { model.config[$0] != standard[$0] }
        }
    }

    private func reset() {
        let standard = PanelConfig()
        switch gesture {
        case .strip(let strip): model.config[strip] = standard[strip]
        case .corners:
            for corner in Corner.allCases { model.config[corner] = standard[corner] }
            model.config.holdTime = standard.holdTime
        }
    }

    @ViewBuilder private func stripSettings(_ strip: Strip) -> some View {
        let item = $model.config[strip]
        Picker(t("Mod", "Mode"), selection: item.mode) {
            Text(t("Kaydırarak ayarla", "Slide to adjust")).tag(StripConfig.Mode.dial)
            Text(t("İşlem yap", "Run action")).tag(StripConfig.Mode.actions)
            Text(t("Kapalı", "Off")).tag(StripConfig.Mode.off)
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
                Text(t("Hassasiyet", "Sensitivity"))
                Slider(
                    value: Binding(get: { item.wrappedValue.sensitivity }, set: { item.wrappedValue.sensitivity = ($0 * 10).rounded() / 10 }),
                    in: 0.3...3
                )
                .accessibilityLabel(t("Hassasiyet", "Sensitivity"))
                Text("\(decimal(item.wrappedValue.sensitivity))×")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: 36, alignment: .trailing)
            }
            Hint(strip.isVertical ? t("Kenardan başlat, yukarı aşağı kaydır.", "Start at the edge and slide up or down.") : t("Kenardan başlat, sağa sola kaydır.", "Start at the edge and slide left or right."))
        case .actions:
            ForEach(Direction.allCases, id: \.self) { direction in
                ActionEditor(model: model, title: strip.title(direction), symbol: strip.arrow(direction), action: item[direction])
            }
            Hint(t("Şeridin bir ucundan başlat, yarısından fazlasını geç. Çubuk dolunca bırak.", "Start at one end and slide past the middle. Release when the bar is full."))
        case .off:
            Hint(t("Bu şerit hiçbir şey yapmaz.", "This edge does nothing."))
        }
    }

    @ViewBuilder private var cornerSettings: some View {
        ForEach(Corner.allCases, id: \.self) { corner in
            ActionEditor(model: model, title: corner.title, symbol: corner.symbol, action: $model.config[corner])
        }
        HStack(spacing: 10) {
            Text(t("Basma süresi", "Hold time"))
            Slider(value: Binding(get: { model.config.holdTime }, set: { model.config.holdTime = ($0 * 10).rounded() / 10 }), in: 0.3...1.5)
                .accessibilityLabel(t("Basma süresi", "Hold time"))
            Text(t("\(decimal(model.config.holdTime)) sn", "\(decimal(model.config.holdTime)) s"))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 44, alignment: .trailing)
        }
        Hint(t("Parmağını köşeye koyup çubuk dolana kadar bekle. Bastırıp tıklaman gerekmez. Vazgeçmek için dolmadan kaldır.", "Rest a finger in the corner until the bar fills. No need to click. Lift it early to cancel."))
        if Corner.allCases.contains(where: { model.config[$0].kind.isDrastic }) {
            Hint(t("Mac'i veya tüm uygulamaları kapatan işler yanlışlıkla çalışmasın diye en az 1,5 saniye ister.", "Actions that shut down your Mac or quit all apps need at least 1.5 seconds, so they don't run by accident."))
        }
    }
}

struct PageHeader<Trailing: View>: View {
    let title: String
    let back: () -> Void
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(spacing: 8) {
            Button(action: back) {
                Image(systemName: "chevron.left").font(.system(size: 14, weight: .semibold)).frame(width: 26, height: 26).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(t("Geri", "Back"))
            Text(title).font(.title3.weight(.semibold))
            Spacer()
            trailing
        }
    }
}

struct Hint: View {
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

struct ActionEditor: View {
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
        .modifier(CardStyle())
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
            Picker(t("Uygulama", "App"), selection: Binding(get: { action.target }, set: { $0 == Self.elsewhere ? pick(action.kind) : (action.target = $0) })) {
                Text(t("Uygulama seç", "Choose app")).tag(String?.none)
                // Liste gelene kadar ya da uygulama başka yerdeyse seçili ad kaybolmasın.
                if let target = action.target, !apps.contains(where: { $0.path == target }) {
                    AppLabel(path: target, name: InstalledApp.name(of: target)).tag(Optional(target))
                }
                ForEach(apps) { AppLabel(path: $0.path, name: $0.name).tag(Optional($0.path)) }
                Divider()
                Text(t("Başka yerden seç…", "Choose elsewhere…")).tag(Optional(Self.elsewhere))
            }
            .labelsHidden()
        case .file:
            HStack(spacing: 8) {
                ActionIcon(action: action, size: 15)
                Text(action.targetName ?? t("Seçilmedi", "Not chosen")).lineLimit(1).truncationMode(.middle)
                Spacer()
                Button(t("Değiştir…", "Change…")) { pick(action.kind) }
            }
        case .url:
            TextField(t("Adres", "Address"), text: Binding(get: { action.target ?? "" }, set: { action.target = $0 }), prompt: Text("youtube.com"))
                .textFieldStyle(.roundedBorder)
                .labelsHidden()
            if action.target?.isEmpty == false, action.url == nil {
                Text(t("Bu bir web adresine benzemiyor.", "This doesn't look like a web address.")).font(.callout).foregroundStyle(.orange)
            }
        case .shortcut:
            if shortcuts?.isEmpty == true {
                Text(t("Henüz kestirmen yok.", "You don't have any shortcuts yet.")).foregroundStyle(.secondary)
            } else {
                Picker(t("Kestirme", "Shortcut"), selection: $action.target) {
                    Text(t("Kestirme seç", "Choose shortcut")).tag(String?.none)
                    // Liste gelene kadar ya da kestirme silinmişse seçili ad kaybolmasın.
                    ForEach(names, id: \.self) { Text($0).tag(Optional($0)) }
                }
                .labelsHidden()
            }
            HStack(alignment: .firstTextBaseline) {
                Hint(t("Wi-Fi, Bluetooth, Odak gibi ayarlar için Kestirmeler'de bir kestirme yapıp burada seç.", "For Wi-Fi, Bluetooth or Focus, make a shortcut in the Shortcuts app and choose it here."))
                Spacer()
                Button(t("Kestirmeler", "Shortcuts")) { NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Shortcuts.app")) }
            }
        case .amount:
            let amount = action.amount ?? ActionConfig.defaultAmount
            HStack(spacing: 10) {
                Slider(value: Binding(get: { amount }, set: { action.amount = ($0 * 20).rounded() / 20 }), in: 0...1)
                    .accessibilityLabel(t("Değer", "Level"))
                Text(percent(amount)).monospacedDigit().foregroundStyle(.secondary).frame(width: 42, alignment: .trailing)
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
            panel.message = kind == .openApp ? t("Hangi uygulama açılsın?", "Which app should open?") : t("Hangi uygulama kapatılsın?", "Which app should quit?")
        } else {
            panel.canChooseDirectories = true
            panel.message = t("Hangi dosya veya klasör açılsın?", "Which file or folder should open?")
        }
        panel.prompt = t("Seç", "Choose")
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
            Hint(denied ? t("Otomasyon ayarlarında Panel'e loginwindow iznini aç.", "Turn on loginwindow for Panel in the Automation settings.") : t("Mac'i kapatmak için macOS bir kez onay ister.", "macOS asks for your permission once before Panel can shut down your Mac."))
            Spacer()
            Button(denied ? t("Ayarları aç", "Open settings") : t("İzin ver", "Allow")) {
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

/// Trackpad'in küçük ikizi: hareketler gerçek yerinde ve tıklanabilir.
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
                    corners
                    vertical(.right)
                }
                horizontal(.bottom)
            }
            .padding(9)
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
                    chip(tint: .white, dimmed: true) { Text(t("Kapalı", "Off")) }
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

    private var corners: some View {
        zone(.corners) {
            VStack {
                HStack { label(.topLeft); Spacer(minLength: 6); label(.topRight) }
                Spacer()
                HStack { label(.bottomLeft); Spacer(minLength: 6); label(.bottomRight) }
            }
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func label(_ corner: Corner) -> some View {
        let action = model.config[corner]
        let icon = Image(systemName: corner.symbol).font(.system(size: 9, weight: .bold)).opacity(0.7)
        return HStack(spacing: 4) {
            if corner.isLeft { icon }
            Text(action.title).lineLimit(1).truncationMode(.tail)
            if !corner.isLeft { icon }
        }
        .font(.system(size: 11, weight: .semibold))
        .foregroundStyle(action.kind.tint.opacity(action.isReady ? 0.85 : 0.3))
    }
}
