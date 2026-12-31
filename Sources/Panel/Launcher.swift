import AppKit
import Carbon.HIToolbox
import Observation
import PanelCore
import SwiftUI

/// Arama çubuğu ve son kopyalananlar aynı pencereyi paylaşır.
@MainActor
@Observable
final class LauncherModel {
    enum Mode { case search, clipboard }

    enum Icon {
        case symbol(String)
        case app(String)
        case image(NSImage)
    }

    struct Row: Identifiable {
        let id: String
        let icon: Icon
        let title: String
        var detail: String?
        /// Hesap sonucu gibi öne çıkan satır.
        var isLarge = false
        /// Pencere kapandıktan sonra çalışır.
        let run: () -> Void
    }

    private(set) var mode = Mode.search
    private(set) var rows: [Row] = []
    var selection = 0
    /// Her açılışta artar; metin alanı yeniden odaklansın diye.
    private(set) var session = 0
    var query = "" { didSet { if query != oldValue { selection = 0; update() } } }

    @ObservationIgnored var tools = ToolsConfig()
    @ObservationIgnored let clipboard: ClipboardStore
    @ObservationIgnored var onPick: (ClipEntry) -> Void = { _ in }
    @ObservationIgnored var open: (URL) -> Void = { NSWorkspace.shared.open($0) }
    @ObservationIgnored var copy: (String) -> Void = { text in
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
    @ObservationIgnored private var apps: [InstalledApp] = []
    @ObservationIgnored private var launches: [String: Int]
    @ObservationIgnored private let remembersLaunches: Bool
    @ObservationIgnored private let decimalComma = Locale.current.decimalSeparator == ","

    init(clipboard: ClipboardStore, persistent: Bool = true) {
        self.clipboard = clipboard
        remembersLaunches = persistent
        launches = persistent ? UserDefaults.standard.dictionary(forKey: "launches") as? [String: Int] ?? [:] : [:]
    }

    func begin(_ mode: Mode) {
        self.mode = mode
        query = ""
        selection = 0
        session += 1
        update()
        if mode == .search { loadApps() }
    }

    /// Yeni kurulan uygulamalar da çıksın diye her açılışta arka planda tazelenir.
    func loadApps() {
        Task {
            apps = await InstalledApp.all()
            if mode == .search, !query.isEmpty { update() }
        }
    }

    func update() {
        rows = mode == .search ? searchRows() : clipboardRows()
        selection = min(selection, max(0, rows.count - 1))
    }

    var emptyText: String? {
        guard rows.isEmpty, mode == .clipboard else { return nil }
        if !query.isEmpty { return t("Eşleşen bir kopya yok", "No matching copies") }
        return tools.clipboardEnabled ? t("Kopyaladıkların burada görünecek", "Things you copy will show up here") : t("Kayıt kapalı. Panel ayarlarındaki Araçlar bölümünden açabilirsin.", "History is off. Turn it on under Tools in Panel's settings.")
    }

    // MARK: - Arama

    private func searchRows() -> [Row] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return [] }
        var rows: [Row] = []

        if let value = Calculator.evaluate(text, decimalComma: decimalComma) {
            let plain = Calculator.format(value, decimalComma: decimalComma, grouping: false)
            rows.append(Row(
                id: "sonuç", icon: .symbol("equal"), title: Calculator.format(value, decimalComma: decimalComma, grouping: true),
                detail: t("Sonucu kopyala", "Copy result"), isLarge: true, run: { [copy] in copy(plain) }
            ))
        }

        let folded = Matcher.fold(text)
        let matches = apps.compactMap { app -> (InstalledApp, Int)? in
            guard let best = app.keys.compactMap({ Matcher.score(folded, in: $0) }).max() else { return nil }
            return (app, best + min(launches[app.path] ?? 0, 9)) // Sık açtıkların benzerlerinin önüne geçer.
        }
        .sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0.name.count < $1.0.name.count }
        rows += matches.prefix(6).map { app, _ in
            Row(id: app.path, icon: .app(app.path), title: app.name, detail: t("Uygulama", "App"), run: { [weak self] in self?.launch(app) })
        }

        // "youtube.com" ya da "https://…" yazıldıysa.
        if text.contains("."), rows.first?.id != "sonuç", let url = ActionConfig(.openURL, target: text).url {
            rows.append(Row(id: "adres", icon: .symbol("globe"), title: text, detail: t("Siteyi aç", "Open site"), run: { [open] in open(url) }))
        }
        if let url = tools.engine.url(for: text) {
            rows.append(Row(id: "web", icon: .symbol("magnifyingglass"), title: text, detail: t("\(tools.engine.title)'da ara".turkishSuffix(tools.engine), "Search \(tools.engine.title)"), run: { [open] in open(url) }))
        }
        return rows
    }

    private func launch(_ app: InstalledApp) {
        launches[app.path, default: 0] += 1
        if remembersLaunches { UserDefaults.standard.set(launches, forKey: "launches") }
        open(URL(fileURLWithPath: app.path))
    }

    // MARK: - Son kopyalananlar

    private static let ago = RelativeDateTimeFormatter()

    private func clipboardRows() -> [Row] {
        Self.ago.locale = Localization.shared.language.locale
        return clipboard.history.search(query, in: { $0.kind == .image ? "\($0.text) \($0.preview)" : $0.text }).map { entry in
            let app = entry.source.flatMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }
            let time = Date().timeIntervalSince(entry.date) < 60 ? t("az önce", "just now") : Self.ago.localizedString(for: entry.date, relativeTo: Date())
            return Row(
                id: entry.id.uuidString, icon: icon(entry), title: entry.preview,
                detail: [app.map { InstalledApp.name(of: $0.path) }, time].compactMap { $0 }.joined(separator: " · "),
                run: { [weak self] in self?.onPick(entry) }
            )
        }
    }

    private func icon(_ entry: ClipEntry) -> Icon {
        switch entry.kind {
        case .text: .symbol("text.alignleft")
        case .link: .symbol("link")
        case .files: entry.text.split(separator: "\n").first.map { .app(String($0)) } ?? .symbol("doc")
        case .image: clipboard.thumbnail(entry).map { .image($0) } ?? .symbol("photo")
        }
    }

    /// Seçili kopyayı listeden siler.
    func removeSelected() {
        guard mode == .clipboard, rows.indices.contains(selection), let id = UUID(uuidString: rows[selection].id),
              let entry = clipboard.history.entries.first(where: { $0.id == id })
        else { return }
        clipboard.remove(entry)
        update()
    }
}

private extension String {
    /// "Google'da", "Bing'de"
    func turkishSuffix(_ engine: WebEngine) -> String { engine == .bing ? replacingOccurrences(of: "'da", with: "'de") : self }
}

extension ClipEntry {
    /// Tek satırlık görünüm.
    var preview: String {
        if kind == .files {
            let names = text.split(separator: "\n").map { ($0 as NSString).lastPathComponent }
            return names.count == 1 ? names[0] : t("\(names.count) dosya", "\(names.count) files") + ": " + names.prefix(3).joined(separator: ", ")
        }
        // Kayıtta "Görsel 320 × 200" yazar.
        if kind == .image { return t("Görsel", "Image") + text.dropFirst("Görsel".count) }
        return String(text.prefix(400)).split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}

// MARK: - Görünüm

struct LauncherView: View {
    @Bindable var model: LauncherModel
    let run: (Int) -> Void
    @FocusState private var focused: Bool
    /// Pencere açılınca ya da liste kayınca duran farenin altındaki satır seçilmesin.
    @State private var mouse = NSEvent.mouseLocation

    static let width: CGFloat = 640
    static let fieldHeight: CGFloat = 60
    static let rowHeight: CGFloat = 46
    static let footerHeight: CGFloat = 30
    static let visibleRows = 8

    static func height(_ model: LauncherModel) -> CGFloat {
        var height = fieldHeight
        if !model.rows.isEmpty { height += CGFloat(min(model.rows.count, visibleRows)) * rowHeight + 13 }
        if model.emptyText != nil { height += 64 }
        if model.mode == .clipboard { height += footerHeight }
        return height
    }

    var body: some View {
        VStack(spacing: 0) {
            field
            if !model.rows.isEmpty {
                Divider()
                list
            }
            if let text = model.emptyText {
                Divider()
                Text(text).font(.system(size: 14)).foregroundStyle(.secondary).frame(maxWidth: .infinity).frame(height: 63)
            }
            if model.mode == .clipboard { footer }
        }
        .frame(width: Self.width)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Backdrop())
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.primary.opacity(0.12), lineWidth: 1) }
        .onChange(of: model.session, initial: true) { focused = true; mouse = NSEvent.mouseLocation }
        .onChange(of: model.selection) { mouse = NSEvent.mouseLocation }
    }

    private var field: some View {
        HStack(spacing: 12) {
            Image(systemName: model.mode == .search ? "magnifyingglass" : "list.clipboard")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 26)
            TextField(model.mode == .search ? t("Ara, aç veya hesapla", "Search, open or calculate") : t("Kopyaladıklarında ara", "Search your copies"), text: $model.query)
                .textFieldStyle(.plain)
                .font(.system(size: 22))
                .focused($focused)
        }
        .padding(.horizontal, 18)
        .frame(height: Self.fieldHeight)
    }

    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(model.rows.enumerated()), id: \.element.id) { index, row in
                        LauncherRow(row: row, number: index, isSelected: index == model.selection)
                            .onTapGesture { run(index) }
                            .onHover { if $0, NSEvent.mouseLocation != mouse { model.selection = index } }
                            .id(row.id)
                    }
                }
                .padding(6)
            }
            .scrollIndicators(.never)
            .onChange(of: model.selection) { _, new in
                if model.rows.indices.contains(new) { proxy.scrollTo(model.rows[new].id) }
            }
            .onChange(of: model.session) { if let first = model.rows.first { proxy.scrollTo(first.id, anchor: .top) } }
        }
    }

    private var footer: some View {
        HStack(spacing: 16) {
            Text(model.tools.pastesDirectly ? t("↩ yapıştır", "↩ paste") : t("↩ kopyala", "↩ copy"))
            Text(t("⌥⌫ listeden sil", "⌥⌫ remove from list"))
            Spacer()
            Text(t("\(model.rows.count) öğe", model.rows.count == 1 ? "1 item" : "\(model.rows.count) items"))
        }
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 18)
        .frame(height: Self.footerHeight)
        .background(.primary.opacity(0.04))
    }
}

private struct LauncherRow: View {
    let row: LauncherModel.Row
    let number: Int
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 12) {
            icon.frame(width: 34, height: 30)
            Text(row.title)
                .font(.system(size: row.isLarge ? 20 : 14, weight: row.isLarge ? .semibold : .regular))
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 12)
            if let detail = row.detail {
                Text(detail).font(.system(size: 12)).lineLimit(1).opacity(0.65).layoutPriority(1)
            }
            Text(number < 9 ? "⌘\(number + 1)" : "").font(.system(size: 11).monospacedDigit()).opacity(0.5).frame(width: 24, alignment: .trailing)
        }
        .foregroundStyle(isSelected ? Color.white : .primary)
        .padding(.horizontal, 10)
        .frame(height: LauncherView.rowHeight)
        .background(isSelected ? Color.accentColor : .clear, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    @ViewBuilder private var icon: some View {
        switch row.icon {
        case .symbol(let name): Image(systemName: name).font(.system(size: 16, weight: .medium)).opacity(0.8)
        case .app(let path): Image(nsImage: NSWorkspace.shared.icon(forFile: path)).resizable().scaledToFit()
        case .image(let image): Image(nsImage: image).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 3))
        }
    }
}

private struct Backdrop: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .popover
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

// MARK: - Pencere

/// Klavyeyi alır ama öndeki uygulamayı arkaya atmaz; kapanınca yazdığın yer hâlâ odaktadır.
private final class LauncherWindow: NSPanel {
    var onKey: (NSEvent) -> Bool = { _ in false }
    override var canBecomeKey: Bool { true }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        event.type == .keyDown && onKey(event) || super.performKeyEquivalent(with: event)
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, onKey(event) { return }
        super.sendEvent(event)
    }
}

@MainActor
final class Launcher: NSObject, NSWindowDelegate {
    let model: LauncherModel
    private lazy var window = makeWindow()

    init(model: LauncherModel) { self.model = model }

    var isOpen: Bool { window.isVisible }

    /// Aynı kısayol ikinci kez basılınca kapatır.
    func toggle(_ mode: LauncherModel.Mode) {
        if window.isVisible, model.mode == mode { return close() }
        model.begin(mode)
        let screen = NSScreen.underCursor.visibleFrame
        window.setFrameTopLeftPoint(NSPoint(x: screen.midX - LauncherView.width / 2, y: screen.maxY - screen.height * 0.18))
        fit()
        window.makeKeyAndOrderFront(nil)
    }

    func close() {
        guard window.isVisible else { return }
        window.orderOut(nil)
        Focus.giveBack()
    }

    func pickFirst() { run(0) }

    func windowDidResignKey(_ notification: Notification) { close() }

    private func makeWindow() -> LauncherWindow {
        let window = LauncherWindow(
            contentRect: NSRect(x: 0, y: 0, width: LauncherView.width, height: LauncherView.fieldHeight),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.level = .modalPanel
        window.hidesOnDeactivate = false
        window.isReleasedWhenClosed = false
        window.animationBehavior = .none
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        window.title = t("Panel arama", "Panel search")
        window.delegate = self
        window.onKey = { [weak self] in self?.handle($0) ?? false }
        let view = NSHostingView(rootView: LauncherView(model: model) { [weak self] in self?.run($0) })
        view.sizingOptions = []
        view.safeAreaRegions = []
        window.contentView = view
        observe()
        return window
    }

    /// Satır sayısı değiştikçe pencere üst kenarı sabit kalarak uzar.
    private func observe() {
        withObservationTracking { _ = (model.rows.count, model.mode, model.query) } onChange: { [weak self] in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self?.fit()
                    self?.observe()
                }
            }
        }
    }

    private func fit() {
        var frame = window.frame
        let height = LauncherView.height(model)
        guard frame.height != height || frame.width != LauncherView.width else { return }
        frame.origin.y += frame.height - height
        frame.size = NSSize(width: LauncherView.width, height: height)
        window.setFrame(frame, display: true)
        window.invalidateShadow()
    }

    private func handle(_ event: NSEvent) -> Bool {
        let modifiers = Shortcut.Modifiers(event.modifierFlags)
        let count = model.rows.count
        switch Int(event.keyCode) {
        case kVK_Escape:
            close()
        case kVK_DownArrow where count > 0:
            model.selection = (model.selection + 1) % count
        case kVK_UpArrow where count > 0:
            model.selection = (model.selection + count - 1) % count
        case kVK_Return, kVK_ANSI_KeypadEnter:
            run(model.selection)
        case kVK_Delete where modifiers == .option && model.mode == .clipboard:
            model.removeSelected()
        default:
            guard modifiers == .command, let number = event.charactersIgnoringModifiers.flatMap(Int.init), (1...9).contains(number) else { return false }
            run(number - 1)
        }
        return true
    }

    private func run(_ index: Int) {
        guard model.rows.indices.contains(index) else { return }
        let action = model.rows[index].run
        close()
        action()
    }
}
