import Bridge
import Foundation

/// O an çalan video veya müzik: tarayıcı, Spotify, Müzik, QuickTime…
enum NowPlaying {
    enum State: Equatable, Sendable {
        case nothing
        /// Canlı yayın gibi süresi olmayan içerik.
        case unseekable
        case playing(position: Double, duration: Double)
    }

    static func seek(to seconds: Double) { _ = PBNowPlayingSeek(seconds) }

    static func read() async -> State {
        await Task.detached(priority: .userInitiated) {
            var duration = 0.0, position = 0.0
            if PBNowPlayingGet(&duration, &position) { return state(position, duration) }
            return readWithScript()
        }.value
    }

    private static func state(_ position: Double, _ duration: Double) -> State {
        duration.isFinite && duration > 1 ? .playing(position: min(max(0, position), duration), duration: duration) : .unseekable
    }

    // macOS 15.4'ten beri çalan medyayı yalnızca Apple'ın kendi araçları okuyabiliyor.
    // osascript onlardan biri; tek seferlik çağrı yaklaşık 0,1 saniye sürüyor.
    private static let script = """
        $.NSBundle.bundleWithPath('/System/Library/PrivateFrameworks/MediaRemote.framework/').load;
        const item = $.NSClassFromString('MRNowPlayingRequest').localNowPlayingItem;
        let out = '';
        if (!item.isNil() && !item.nowPlayingInfo.isNil()) {
          const get = k => item.nowPlayingInfo.valueForKey('kMRMediaRemoteNowPlayingInfo' + k);
          const num = k => { const v = get(k); return v.isNil() ? 0 : Number(ObjC.unwrap(v)); };
          const stamp = get('Timestamp');
          const passed = stamp.isNil() ? 0 : -stamp.timeIntervalSinceNow;
          out = num('Duration') + ' ' + (num('ElapsedTime') + passed * num('PlaybackRate'));
        }
        out
        """

    private static func readWithScript() -> State {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-l", "JavaScript", "-e", script]
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return .nothing }
        DispatchQueue.global().asyncAfter(deadline: .now() + 2) { if process.isRunning { process.terminate() } }
        let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        let numbers = output.split(whereSeparator: \.isWhitespace).compactMap { Double($0) }
        return numbers.count == 2 ? state(numbers[1], numbers[0]) : output.contains { !$0.isWhitespace } ? .unseekable : .nothing
    }
}
