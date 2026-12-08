import Foundation
import AVFoundation

enum Storage {
    static let audioExts = ["m4a", "mp3", "aac", "wav", "flac"]

    static var downloadsDir: URL {
        ensure(FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Downloads", isDirectory: true))
    }

    static var cacheDir: URL {
        ensure(FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Stream", isDirectory: true))
    }

    private static func ensure(_ u: URL) -> URL {
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }

    static func safeName(_ id: String) -> String {
        id.replacingOccurrences(of: "[^A-Za-z0-9_-]", with: "_", options: .regularExpression)
    }

    static func existingFile(for t: Track, in dir: URL) -> URL? {
        let base = dir.appendingPathComponent(safeName(t.id))
        for e in audioExts {
            let u = base.appendingPathExtension(e)
            if FileManager.default.fileExists(atPath: u.path) { return u }
        }
        return nil
    }

    static func size(of dir: URL) -> Int64 {
        let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        return files.reduce(0) { $0 + Int64((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
    }

    static func clear(_ dir: URL) {
        let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        files.forEach { try? FileManager.default.removeItem(at: $0) }
    }

    /// Удаляет самые старые файлы кэша сверх лимита.
    static func trimCache() {
        let keys: [URLResourceKey] = [.fileSizeKey, .contentAccessDateKey]
        let files = (try? FileManager.default.contentsOfDirectory(at: cacheDir, includingPropertiesForKeys: keys)) ?? []
        var items = files.map { u -> (URL, Int64, Date) in
            let v = try? u.resourceValues(forKeys: Set(keys))
            return (u, Int64(v?.fileSize ?? 0), v?.contentAccessDate ?? .distantPast)
        }
        var total = items.reduce(0) { $0 + $1.1 }
        let limit = AppSettings.cacheLimitBytes
        guard total > limit else { return }
        items.sort { $0.2 < $1.2 }
        for item in items where total > limit {
            try? FileManager.default.removeItem(at: item.0)
            total -= item.1
        }
    }
}

/// Превращает любой трек (с любой площадки) в локальный аудиофайл:
/// прямой поток → скачивание; метаданные (Spotify/Deezer/Apple/Яндекс) → поиск полной версии.
actor StreamResolver {
    static let shared = StreamResolver()

    private var inflight: [String: Task<URL, Error>] = [:]
    private var matches: [String: Track] = [:]

    func localFile(for track: Track) async throws -> URL {
        if let f = Storage.existingFile(for: track, in: Storage.downloadsDir) { return f }
        if let f = Storage.existingFile(for: track, in: Storage.cacheDir) {
            try? (f as NSURL).setResourceValue(Date(), forKey: .contentAccessDateKey)
            return f
        }
        if let task = inflight[track.id] { return try await task.value }
        let task = Task<URL, Error> { try await self.fetch(track) }
        inflight[track.id] = task
        defer { inflight[track.id] = nil }
        return try await task.value
    }

    private func fetch(_ track: Track) async throws -> URL {
        let stream = try await remoteStream(for: track)
        let base = Storage.cacheDir.appendingPathComponent(Storage.safeName(track.id))
        let raw: URL
        switch stream {
        case .file(let u, let ext):
            raw = base.appendingPathExtension(ext)
            try await HTTP.download(u, to: raw)
        case .hls(let u):
            raw = try await HLSDownloader.download(u, base: base)
        }
        let ready = try await AudioFileFixer.ensurePlayable(raw, expected: track.duration)
        Storage.trimCache()
        return ready
    }

    // MARK: - Streams

    private func directStream(_ t: Track) async throws -> RemoteStream {
        switch t.source {
        case .soundcloud where !t.isSnippet:
            return try await SoundCloudService.shared.stream(for: t.sourceId)
        case .youtube:
            return try await YouTubeService.shared.stream(for: t.sourceId)
        case .audius:
            guard let u = await AudiusService.shared.streamURL(t.sourceId) else { throw NetError.badURL }
            return .file(u, ext: "mp3")
        default:
            throw NetError.unavailable("Нет прямого потока")
        }
    }

    func remoteStream(for track: Track) async throws -> RemoteStream {
        if track.source.hasFullStreams, !track.isSnippet, let s = try? await directStream(track) {
            return s
        }
        if let m = matches[track.id], let s = try? await directStream(m) {
            return s
        }
        let query = "\(track.artist) \(track.title)"
        for src in AppSettings.playbackPriority where src != track.source || track.isSnippet {
            let candidates: [Track]
            switch src {
            case .soundcloud: candidates = (try? await SoundCloudService.shared.search(query, limit: 15)) ?? []
            case .youtube: candidates = (try? await YouTubeService.shared.search(query)) ?? []
            case .audius: candidates = (try? await AudiusService.shared.search(query)) ?? []
            default: candidates = []
            }
            let ranked = candidates
                .map { ($0, Self.score($0, target: track)) }
                .filter { $0.1 >= 1.4 }
                .sorted { $0.1 > $1.1 }
                .prefix(2)
            for (c, _) in ranked {
                if let s = try? await directStream(c) {
                    matches[track.id] = c
                    return s
                }
            }
        }
        if let p = track.previewURL { return .file(p, ext: "mp3") }
        throw NetError.unavailable("Полная версия трека не найдена")
    }

    /// Насколько кандидат похож на искомый трек.
    static func score(_ c: Track, target: Track) -> Double {
        let tTitle = Set(Track.normalize(target.title).split(separator: " "))
        let tArtist = Set(Track.normalize(target.artist).split(separator: " "))
        let cAll = Set(Track.normalize(c.title + " " + c.artist).split(separator: " "))
        guard !tTitle.isEmpty else { return 0 }

        var s = 0.0
        s += 2.0 * Double(tTitle.intersection(cAll).count) / Double(tTitle.count)
        if !tArtist.isEmpty {
            s += 1.0 * Double(tArtist.intersection(cAll).count) / Double(tArtist.count)
        }
        if target.duration > 0, c.duration > 0 {
            let d = abs(target.duration - c.duration)
            if d <= 3 { s += 1.0 } else if d <= 10 { s += 0.5 } else if d > 45 { s -= 1.2 }
        }
        let lowered = (c.title + " " + c.artist).lowercased()
        let targetLowered = target.title.lowercased()
        for bad in ["karaoke", "караоке", "cover", "кавер", "instrumental", "минус", "8d", "nightcore", "reaction", "tutorial"]
        where lowered.contains(bad) && !targetLowered.contains(bad) {
            s -= 1.5
        }
        for soft in ["remix", "sped up", "slowed", "live", "speed up"]
        where lowered.contains(soft) && !targetLowered.contains(soft) {
            s -= 0.6
        }
        return s
    }
}

enum HLSDownloader {
    static func download(_ playlist: URL, base: URL) async throws -> URL {
        var playlistURL = playlist
        var text = String(decoding: try await HTTP.data(playlist), as: UTF8.self)

        if text.contains("#EXT-X-STREAM-INF") {
            guard let line = text.split(whereSeparator: \.isNewline).map(String.init)
                    .first(where: { !$0.hasPrefix("#") && !$0.trimmingCharacters(in: .whitespaces).isEmpty }),
                  let u = URL(string: line.trimmingCharacters(in: .whitespaces), relativeTo: playlist)?.absoluteURL
            else { throw NetError.badData }
            playlistURL = u
            text = String(decoding: try await HTTP.data(u), as: UTF8.self)
        }
        if text.contains("#EXT-X-KEY"), !text.contains("METHOD=NONE") {
            throw NetError.unavailable("Зашифрованный поток")
        }

        var initURL: URL?
        var segments: [URL] = []
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("#EXT-X-MAP:"), let uri = line.firstCapture("URI=\"([^\"]+)\"") {
                initURL = URL(string: uri, relativeTo: playlistURL)?.absoluteURL
            } else if !line.hasPrefix("#"), !line.isEmpty,
                      let u = URL(string: line, relativeTo: playlistURL)?.absoluteURL {
                segments.append(u)
            }
        }
        guard !segments.isEmpty else { throw NetError.badData }

        let parts = try await fetchAll(segments)
        var data = Data()
        if let initURL { data.append(try await HTTP.data(initURL)) }
        parts.forEach { data.append($0) }

        let segExt = segments[0].pathExtension.lowercased()
        let ext: String
        if initURL != nil || ["m4s", "mp4", "m4a", "cmfa"].contains(segExt) {
            ext = "m4a"
        } else if segExt == "aac" {
            ext = "aac"
        } else if segExt == "ts" {
            throw NetError.unavailable("Формат MPEG-TS")
        } else {
            ext = "mp3"
        }
        let dest = base.appendingPathExtension(ext)
        try? FileManager.default.removeItem(at: dest)
        try data.write(to: dest)
        return dest
    }

    private static func fetchAll(_ urls: [URL]) async throws -> [Data] {
        try await withThrowingTaskGroup(of: (Int, Data).self) { group in
            var results = [Data?](repeating: nil, count: urls.count)
            var next = 0
            let maxConcurrent = 6
            while next < min(maxConcurrent, urls.count) {
                let i = next
                group.addTask { (i, try await HTTP.data(urls[i], timeout: 25)) }
                next += 1
            }
            while let r = try await group.next() {
                results[r.0] = r.1
                if next < urls.count {
                    let i = next
                    group.addTask { (i, try await HTTP.data(urls[i], timeout: 25)) }
                    next += 1
                }
            }
            return results.compactMap { $0 }
        }
    }
}

/// Проверяет, что файл читается AVAudioFile (нужно для эквалайзера),
/// иначе перепаковывает его в обычный m4a.
enum AudioFileFixer {
    static func isPlayable(_ url: URL, expected: TimeInterval) -> Bool {
        guard let f = try? AVAudioFile(forReading: url), f.length > 0 else { return false }
        let d = Double(f.length) / f.processingFormat.sampleRate
        if expected > 60 { return d > min(expected * 0.5, 60) }
        return d > 5
    }

    static func ensurePlayable(_ url: URL, expected: TimeInterval) async throws -> URL {
        if isPlayable(url, expected: expected) { return url }
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".m4a")
        do {
            try await remux(url, to: tmp)
        } catch {
            if (try? AVAudioFile(forReading: url)) != nil { return url }
            try? FileManager.default.removeItem(at: url)
            throw error
        }
        let final = url.deletingPathExtension().appendingPathExtension("m4a")
        try? FileManager.default.removeItem(at: url)
        try? FileManager.default.removeItem(at: final)
        try FileManager.default.moveItem(at: tmp, to: final)
        return final
    }

    static func remux(_ src: URL, to dest: URL) async throws {
        for preset in [AVAssetExportPresetPassthrough, AVAssetExportPresetAppleM4A] {
            let asset = AVURLAsset(url: src)
            guard let exporter = AVAssetExportSession(asset: asset, presetName: preset) else { continue }
            try? FileManager.default.removeItem(at: dest)
            exporter.outputURL = dest
            exporter.outputFileType = .m4a
            await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
                exporter.exportAsynchronously { c.resume() }
            }
            if exporter.status == .completed, (try? AVAudioFile(forReading: dest)) != nil { return }
        }
        throw NetError.unavailable("Конвертация аудио")
    }
}
