import AppKit

/// Seçim listesindeki uygulamalar.
struct InstalledApp: Identifiable, Sendable {
    let path: String
    let name: String
    var id: String { path }

    static func all() async -> [InstalledApp] {
        await Task.detached(priority: .userInitiated) {
            var seen = Set<String>()
            return folders
                .flatMap { folder in apps(in: folder, depth: 1) }
                .filter { seen.insert(Bundle(path: $0)?.bundleIdentifier ?? $0).inserted }
                .map { InstalledApp(path: $0, name: name(of: $0)) }
                .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }.value
    }

    /// Finder'da görünen ad, uzantısız.
    static func name(of path: String) -> String {
        let name = FileManager.default.displayName(atPath: path)
        return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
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
