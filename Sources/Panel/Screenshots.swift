import AppKit

/// Yeni ekran görüntüsünü, dosyası kaydedilir kaydedilmez haber verir.
/// Klasörü macOS haber verince okur; arada hiç çalışmaz.
@MainActor
final class ScreenshotWatcher {
    /// Görüntünün png hâli.
    var onShot: (Data) -> Void = { _ in }
    /// Klasöre izin verilmediyse.
    var onAccessChange: (Bool) -> Void = { _ in }

    private var source: DispatchSourceFileSystemObject?
    private var watched: URL?
    private var newest = Date()
    private var observer: SettingObserver?

    private nonisolated static let settings = "com.apple.screencapture"

    /// Kullanıcının ekran görüntüsü klasörü; seçmediyse Masaüstü.
    static var folder: URL {
        let path = UserDefaults(suiteName: settings)?.string(forKey: "location") ?? "~/Desktop"
        return URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true)
    }

    /// Sağ alttaki önizleme. Açıkken macOS dosyayı ancak o kaybolunca kaydeder.
    static var showsPreview: Bool {
        get { UserDefaults(suiteName: settings)?.object(forKey: "show-thumbnail") as? Bool ?? true }
        set {
            CFPreferencesSetAppValue("show-thumbnail" as CFString, newValue as CFBoolean, settings as CFString)
            CFPreferencesAppSynchronize(settings as CFString)
        }
    }

    /// macOS'in aracı en son kullanılan kiple açılır. Kayıtta kaldıysa, fotoğraf çekmek isteyen
    /// video başlatır ve ekran kayıt bitene kadar kararmış kalır.
    static func preferStill() {
        CFPreferencesSetAppValue("video" as CFString, kCFBooleanFalse, settings as CFString)
        CFPreferencesAppSynchronize(settings as CFString)
    }

    func start(folder: URL? = nil) {
        if folder == nil, observer == nil {
            // Klasör ekran görüntüsü aracından değiştirilirse yenisini izle.
            observer = SettingObserver(suite: Self.settings, key: "location") { [weak self] in
                guard let self, source != nil else { return }
                stop()
                start()
            }
        }
        let folder = folder ?? Self.folder
        guard watched != folder else { return }
        stop()
        watched = folder
        newest = Date()
        Task {
            // İlk erişimde macOS izin sorabilir ve yanıtı bekler; ana iş parçacığı takılmasın.
            let descriptor = await Task.detached { open(folder.path(percentEncoded: false), O_EVTONLY) }.value
            guard watched == folder else { if descriptor >= 0 { close(descriptor) }; return }
            guard descriptor >= 0 else {
                watched = nil
                return onAccessChange(false)
            }
            onAccessChange(await Self.canList(folder))
            let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: descriptor, eventMask: .write, queue: .main)
            source.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.look() } }
            source.setCancelHandler { close(descriptor) }
            source.resume()
            self.source = source
        }
    }

    func stop() {
        source?.cancel()
        source = nil
        watched = nil
    }

    private nonisolated static func canList(_ folder: URL) async -> Bool {
        await Task.detached { (try? FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) != nil }.value
    }

    private func look() {
        guard let folder = watched else { return }
        let since = newest
        Task {
            guard let (date, png) = await Self.newScreenshot(in: folder, since: since), date > newest else { return }
            newest = date
            onShot(png)
        }
    }

    private nonisolated static func newScreenshot(in folder: URL, since: Date) async -> (Date, Data)? {
        await Task.detached(priority: .userInitiated) {
            let files = (try? FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: [.creationDateKey], options: .skipsHiddenFiles
            )) ?? []
            let new = files.compactMap { file -> (URL, Date)? in
                guard ["png", "jpg", "jpeg", "heic", "tiff"].contains(file.pathExtension.lowercased()),
                      let date = try? file.resourceValues(forKeys: [.creationDateKey]).creationDate, date > since, isScreenshot(file)
                else { return nil }
                return (file, date)
            }.max { $0.1 < $1.1 }
            guard let new, let data = try? Data(contentsOf: new.0) else { return nil }
            if new.0.pathExtension.lowercased() == "png" { return (new.1, data) }
            return NSBitmapImageRep(data: data)?.representation(using: .png, properties: [:]).map { (new.1, $0) }
        }.value
    }

    /// macOS ekran görüntülerini işaretler; klasöre atılan başka resimler sayılmaz.
    private nonisolated static func isScreenshot(_ file: URL) -> Bool {
        getxattr(file.path(percentEncoded: false), "com.apple.metadata:kMDItemIsScreenCapture", nil, 0, 0, 0) > 0
    }
}

/// Başka bir uygulamanın ayarı değişince haber verir.
private final class SettingObserver: NSObject {
    private let defaults: UserDefaults
    private let key: String
    private let action: @MainActor () -> Void

    init?(suite: String, key: String, action: @escaping @MainActor () -> Void) {
        guard let defaults = UserDefaults(suiteName: suite) else { return nil }
        self.defaults = defaults
        self.key = key
        self.action = action
        super.init()
        defaults.addObserver(self, forKeyPath: key, context: nil)
    }

    deinit { defaults.removeObserver(self, forKeyPath: key) }

    override func observeValue(forKeyPath: String?, of: Any?, change: [NSKeyValueChangeKey: Any]?, context: UnsafeMutableRawPointer?) {
        DispatchQueue.main.async { [action] in MainActor.assumeIsolated { action() } }
    }
}
