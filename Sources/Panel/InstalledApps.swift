import AppKit
import PanelCore

/// Seçim listesindeki uygulamalar.
struct InstalledApp: Identifiable, Sendable {
    let path: String
    let name: String
    /// Arama için: Finder'daki ad ve asıl dosya adı ("Hesap Makinesi", "Calculator").
    let keys: [String]
    var id: String { path }

    init(path: String) {
        self.path = path
        name = Self.name(of: path)
        let file = ((path as NSString).lastPathComponent as NSString).deletingPathExtension
        keys = Array(Set([name, file].map(Matcher.fold)))
    }

    static func all() async -> [InstalledApp] {
        await Task.detached(priority: .userInitiated) {
            var seen = Set<String>()
            return (folders.flatMap { apps(in: $0, depth: 1) } + ["/System/Library/CoreServices/Finder.app"])
                .filter { seen.insert(Bundle(path: $0)?.bundleIdentifier ?? $0).inserted }
                .map(InstalledApp.init)
                .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }.value
    }

    /// Finder'daki ad, ama Mac'in değil Panel'in dilinde.
    static func name(of path: String) -> String {
        let language = Localization.shared.language.rawValue
        let key = "\(language) \(path)" as NSString
        if let known = names.object(forKey: key) { return known as String }
        let name = localizedName(of: path, language)
        names.setObject(name as NSString, forKey: key)
        return name
    }

    private static let names = NSCache<NSString, NSString>()

    private static func localizedName(of path: String, _ language: String) -> String {
        let file = ((path as NSString).lastPathComponent as NSString).deletingPathExtension
        func name(in table: NSDictionary?) -> String? { (table?["CFBundleDisplayName"] ?? table?["CFBundleName"]) as? String }
        // Finder da çeviriyi yalnızca paketteki ad dosyanın adıyla aynıysa kullanır.
        guard name(in: NSDictionary(contentsOfFile: "\(path)/Contents/Info.plist")) == file else { return file }
        let resources = "\(path)/Contents/Resources"
        let table = NSDictionary(contentsOfFile: "\(resources)/InfoPlist.loctable")?[language] as? NSDictionary
            ?? NSDictionary(contentsOfFile: "\(resources)/\(language).lproj/InfoPlist.strings")
        return name(in: table) ?? file
    }

    // Safari sistemin ayrı bir bölümünde durur, klasör listesinde çıkmayabilir.
    private static let folders = [
        "/Applications", NSHomeDirectory() + "/Applications", "/System/Applications", "/System/Cryptexes/App/System/Applications",
    ]

    /// Klasördeki uygulamalar ve bir alt klasördekiler ("İzlenceler" gibi).
    private static func apps(in folder: String, depth: Int) -> [String] {
        let items = (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []
        return items.filter { !$0.hasPrefix(".") }.flatMap { item -> [String] in
            let path = "\(folder)/\(item)"
            if item.hasSuffix(".app") { return [path] }
            return depth > 0 ? apps(in: path, depth: depth - 1) : []
        }
    }
}
