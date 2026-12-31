import AppKit
import PanelCore
import SwiftUI

/// Ayarların "Araçlar" bölümü.
struct ToolsPage: View {
    @Bindable var model: AppModel
    let openHotkey: (UUID) -> Void
    @State private var confirmClear = false
    @State private var count = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            card(t("Arama çubuğu", "Search bar"), "magnifyingglass", isOn: $model.tools.searchEnabled) {
                Hint(t("Hesap yap, uygulama aç veya web'de ara.", "Calculate, open apps or search the web."))
                if model.tools.searchEnabled {
                    ShortcutField(field: .search, shortcut: $model.tools.searchShortcut, taken: model.tools.usedShortcuts(except: model.tools.searchShortcut), recorder: model.recorder)
                    if let shortcut = model.tools.searchShortcut, Hotkeys.isUsedBySystem(shortcut) {
                        HStack(alignment: .firstTextBaseline) {
                            Hint(t("\(shortcut.title) şu an Spotlight'ta. Klavye Kısayolları → Spotlight'tan kapatınca Panel'e geçer.",
                                   "Spotlight uses \(shortcut.title) now. Turn it off in Keyboard Shortcuts → Spotlight and Panel takes over."))
                            Spacer()
                            Button(t("Ayarları aç", "Open settings")) { open("com.apple.Keyboard-Settings.extension") }
                        }
                    }
                    Picker(t("Web araması", "Web search"), selection: $model.tools.engine) {
                        ForEach(WebEngine.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                }
            }

            card(t("Son kopyalananlar", "Clipboard history"), "list.clipboard", isOn: $model.tools.clipboardEnabled) {
                Hint(t("Kopyaladığın metin, görsel ve dosyaları listeler. Parola yöneticilerinden kopyaladıkların kaydedilmez, liste bu Mac'ten çıkmaz.", "Lists the text, images and files you copy. Copies from password managers aren't saved, and the list never leaves this Mac."))
                // Kapalıyken de görünür: kısayolu seçmek kaydı başlatır.
                ShortcutField(field: .clipboard, shortcut: Binding(get: { model.tools.clipboardShortcut }, set: {
                    model.tools.clipboardShortcut = $0
                    if $0 != nil { model.tools.clipboardEnabled = true }
                }), taken: model.tools.usedShortcuts(except: model.tools.clipboardShortcut), recorder: model.recorder)
                if model.tools.clipboardEnabled {
                    Toggle(t("Seçince doğrudan yapıştır", "Paste right after choosing"), isOn: $model.tools.pastesDirectly).toggleStyle(.checkbox)
                        .onChange(of: model.tools.pastesDirectly) { _, on in if on, !model.canPaste { Tools.requestPasting() } }
                    if model.tools.pastesDirectly, !model.canPaste {
                        HStack(alignment: .firstTextBaseline) {
                            Hint(t("macOS izin istiyor: Erişilebilirlik listesinde Panel'i aç. O zamana kadar yalnızca kopyalar.", "macOS needs your permission: turn on Panel under Accessibility. Until then it only copies."))
                            Spacer()
                            Button(t("Ayarları aç", "Open settings")) { open("com.apple.preference.security?Privacy_Accessibility") }
                        }
                    }
                    if count > 0 {
                        Button(t("Listeyi temizle…", "Clear list…")) { confirmClear = true }
                            .confirmationDialog(t("\(count) kopya silinsin mi?", count == 1 ? "Delete 1 copy?" : "Delete \(count) copies?"), isPresented: $confirmClear) {
                                Button(t("Sil", "Delete"), role: .destructive) { model.clearClipboard(); count = 0 }
                                Button(t("Vazgeç", "Cancel"), role: .cancel) {}
                            }
                    }
                }
            }

            hotkeysCard
            awakeCard

            card(t("Ekran görüntüsü", "Screenshots"), "camera.viewfinder", isOn: $model.tools.copiesScreenshots) {
                Hint(t("Aldığın ekran görüntüsü panoya da kopyalanır, ⌘V ile yapıştırırsın.", "Screenshots are also copied, so you can paste them with ⌘V."))
                if model.tools.copiesScreenshots {
                    if !model.canReadScreenshots {
                        HStack(alignment: .firstTextBaseline) {
                            Hint(t("Ekran görüntüsü klasörüne izin yok. Dosyalar ve Klasörler'de Panel'i aç.", "Panel can't read the screenshot folder. Turn it on under Files and Folders."))
                            Spacer()
                            Button(t("Ayarları aç", "Open settings")) { open("com.apple.preference.security?Privacy_FilesAndFolders") }
                        }
                    }
                    Toggle(t("Sağ alttaki önizlemeyi gösterme", "Hide the preview in the corner"), isOn: Binding(get: { !model.showsPreview }, set: { model.showsPreview = !$0 }))
                        .toggleStyle(.checkbox)
                    if model.showsPreview { Hint(t("Önizleme açıkken ⌘V, o kaybolunca (yaklaşık 5 saniye) çalışır.", "With the preview on, ⌘V works once it disappears (about 5 seconds).")) }
                }
                if model.tools.copiesScreenshots || model.tools.clipboardEnabled {
                    Toggle(t("Fotoğraf yapışınca panodan kalksın", "Paste each photo only once"), isOn: $model.tools.pastesPhotosOnce).toggleStyle(.checkbox)
                    if model.tools.pastesPhotosOnce {
                        Hint(t("Aynı fotoğraf ikinci ⌘V'de yapışmaz.", "A second ⌘V won't paste the same photo again.") + " " + (model.tools.clipboardEnabled
                            ? t("Yeniden gerekirse son kopyalananlardan seç.", "Pick it from clipboard history if you need it.")
                            : t("Dosyası klasöründe durur.", "The file stays in its folder.")))
                    }
                }
            }
        }
        .onAppear { count = model.clipboardCount() }
    }

    private var hotkeysCard: some View {
        let title = t("Klavye kısayolları", "Keyboard shortcuts"), count = model.tools.hotkeys.count
        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 10) {
                if count == 0 {
                    Label(title, systemImage: "keyboard").fontWeight(.medium)
                    Spacer()
                } else {
                    Button { model.showsHotkeys.toggle() } label: {
                        HStack(spacing: 6) {
                            Label(title, systemImage: "keyboard").fontWeight(.medium)
                            Spacer()
                            Text("\(count)").monospacedDigit().foregroundStyle(.secondary)
                            Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                                .rotationEffect(.degrees(model.showsHotkeys ? 90 : 0))
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(title), \(count)")
                    .accessibilityValue(model.showsHotkeys ? t("açık", "expanded") : t("kapalı", "collapsed"))
                }
                Button(t("Ekle", "Add")) {
                    let new = Hotkey(action: .init(.openApp))
                    model.tools.hotkeys.append(new)
                    openHotkey(new.id)
                }
                .controlSize(.small)
            }
            if count == 0 {
                Hint(t("İstediğin tuşlara uygulama, site veya başka bir işlem bağla.", "Give any keys an app, a website or another action."))
            } else if model.showsHotkeys {
                VStack(spacing: 0) {
                    ForEach(model.tools.hotkeys) { hotkey in HotkeyRow(hotkey: hotkey) { openHotkey(hotkey.id) } }
                }
                .padding(.horizontal, -6)
            }
        }
        .modifier(CardStyle())
    }

    private var awakeCard: some View {
        let awake = KeepAwake.shared
        return card(t("Uyanık kal", "Keep awake"), "cup.and.saucer", isOn: Binding(get: { awake.isOn }, set: { awake.set($0) })) {
            Hint(t("Mac kendiliğinden uyumaz. Kapağı kapatırsan uyur.", "Your Mac won't sleep on its own. Closing the lid still puts it to sleep."))
            if awake.isOn {
                Picker(t("Süre", "Duration"), selection: $model.tools.awakeMinutes) {
                    ForEach(KeepAwake.durations, id: \.self) { Text(KeepAwake.title($0)).tag($0) }
                }
                Toggle(t("Ekran kapanabilsin", "Let the display turn off"), isOn: $model.tools.awakeLetsDisplaySleep).toggleStyle(.checkbox)
                if let end = awake.end { Hint(t("Bitiş: \(clock(end))", "Ends at \(clock(end))")) }
                if !model.tools.awakeLetsDisplaySleep { Hint(t("Ekran açık kaldıkça pil daha hızlı biter.", "The battery drains faster while the display stays on.")) }
            }
        }
    }

    private func card(_ title: String, _ symbol: String, isOn: Binding<Bool>, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Label(title, systemImage: symbol).fontWeight(.medium)
                Spacer()
                Toggle(title, isOn: isOn).toggleStyle(.switch).controlSize(.small).labelsHidden()
            }
            content()
        }
        .modifier(CardStyle())
    }

    private func open(_ pane: String) {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:\(pane)")!)
    }
}

struct CardStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
    }
}
