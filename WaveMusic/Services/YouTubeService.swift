import Foundation

/// YouTube / YouTube Music через открытые зеркала Piped и Invidious.
/// Аудио отдаётся через прокси зеркала, поэтому работает без VPN.
actor YouTubeService {
    static let shared = YouTubeService()

    private var goodPiped: String?
    private var goodInvidious: String?

    // MARK: - Instance rotation

    private func ordered(_ list: [String], preferred: String?) -> [String] {
        guard let p = preferred, let i = list.firstIndex(of: p) else { return list }
        var l = list
        l.remove(at: i)
        l.insert(p, at: 0)
        return l
    }

    private func piped(_ path: String, _ q: [String: String] = [:]) async throws -> Any {
        for base in ordered(AppSettings.pipedInstances, preferred: goodPiped) {
            do {
                let o = try await HTTP.any(try HTTP.makeURL(base + path, q), timeout: 10)
                if let j = o as? JSON, j["error"] != nil { continue }
                goodPiped = base
                return o
            } catch { continue }
        }
        throw NetError.unavailable("YouTube (Piped)")
    }

    private func invidious(_ path: String, _ q: [String: String] = [:]) async throws -> (Any, String) {
        for base in ordered(AppSettings.invidiousInstances, preferred: goodInvidious) {
            do {
                let o = try await HTTP.any(try HTTP.makeURL(base + path, q), timeout: 10)
                if let j = o as? JSON, j["error"] != nil { continue }
                goodInvidious = base
                return (o, base)
            } catch { continue }
        }
        throw NetError.unavailable("YouTube (Invidious)")
    }

    // MARK: - Mapping

    private static func videoId(from url: String) -> String? {
        url.firstCapture("v=([A-Za-z0-9_-]{11})")
    }

    private static func cleanArtist(_ s: String) -> String {
        s.replacingOccurrences(of: " - Topic", with: "")
            .replacingOccurrences(of: "VEVO", with: "")
            .trimmingCharacters(in: .whitespaces)
    }

    /// «Artist - Title (Official Video)» → (artist, title)
    private static func split(title: String, uploader: String) -> (String, String) {
        let cleaned = title
            .replacingOccurrences(of: "(?i)\\s*[\\(\\[](official|lyric|lyrics|audio|video|music video|клип|премьера)[^\\)\\]]*[\\)\\]]",
                                  with: "", options: .regularExpression)
        let parts = cleaned.components(separatedBy: " - ")
        if parts.count >= 2, !uploader.hasSuffix(" - Topic") {
            return (parts[0].trimmingCharacters(in: .whitespaces),
                    parts.dropFirst().joined(separator: " - ").trimmingCharacters(in: .whitespaces))
        }
        return (cleanArtist(uploader), cleaned.trimmingCharacters(in: .whitespaces))
    }

    private static func pipedTrack(_ j: JSON) -> Track? {
        guard (j.str("type") ?? "stream") == "stream",
              let u = j.str("url"), let id = videoId(from: u),
              let rawTitle = j.str("title") else { return nil }
        let dur = j.num("duration") ?? 0
        if dur > 1200 || dur < 0 { return nil }
        let uploader = j.str("uploaderName") ?? "YouTube"
        let (artist, title) = split(title: rawTitle, uploader: uploader)
        return Track(source: .youtube, sourceId: id, title: title, artist: artist,
                     artworkURL: j.str("thumbnail").flatMap(URL.init(string:)),
                     duration: dur)
    }

    private static func invTrack(_ j: JSON, base: String) -> Track? {
        guard (j.str("type") ?? "video") == "video",
              let id = j.str("videoId"), let rawTitle = j.str("title") else { return nil }
        let dur = j.num("lengthSeconds") ?? 0
        if dur > 1200 { return nil }
        let (artist, title) = split(title: rawTitle, uploader: j.str("author") ?? "YouTube")
        return Track(source: .youtube, sourceId: id, title: title, artist: artist,
                     artworkURL: URL(string: "\(base)/vi/\(id)/hqdefault.jpg"),
                     duration: dur)
    }

    // MARK: - Public

    func search(_ q: String) async throws -> [Track] {
        if let o = try? await piped("/search", ["q": q, "filter": "music_songs"]) as? JSON {
            let r = o.arr("items").compactMap(Self.pipedTrack)
            if !r.isEmpty { return r }
        }
        let (o, base) = try await invidious("/api/v1/search", ["q": q, "type": "video"])
        return (o as? [JSON] ?? []).compactMap { Self.invTrack($0, base: base) }
    }

    func stream(for id: String) async throws -> RemoteStream {
        if let o = try? await piped("/streams/\(id)") as? JSON {
            let streams = o.arr("audioStreams")
                .filter { ($0.str("mimeType") ?? "").contains("mp4") }
                .sorted { ($0.num("bitrate") ?? 0) > ($1.num("bitrate") ?? 0) }
            if let s = streams.first?.str("url"), let u = URL(string: s) {
                return .file(u, ext: "m4a")
            }
        }
        if let r = try? await invidious("/api/v1/videos/\(id)", ["local": "true"]),
           let j = r.0 as? JSON {
            let base = r.1
            let formats = j.arr("adaptiveFormats")
                .filter { ($0.str("type") ?? "").hasPrefix("audio/mp4") }
                .sorted { ($0.num("bitrate") ?? 0) > ($1.num("bitrate") ?? 0) }
            if let s = formats.first?.str("url") {
                let full = s.hasPrefix("http") ? s : base + s
                if let u = URL(string: full) { return .file(u, ext: "m4a") }
            }
        }
        throw NetError.unavailable("Поток YouTube")
    }

    func related(_ id: String) async throws -> [Track] {
        if let o = try? await piped("/streams/\(id)") as? JSON {
            return o.arr("relatedStreams").compactMap(Self.pipedTrack)
        }
        let (o, base) = try await invidious("/api/v1/videos/\(id)")
        return ((o as? JSON)?.arr("recommendedVideos") ?? []).compactMap { Self.invTrack($0, base: base) }
    }

    func playlist(_ id: String) async throws -> (title: String, tracks: [Track]) {
        if let o = try? await piped("/playlists/\(id)") as? JSON {
            return (o.str("name") ?? "YouTube", o.arr("relatedStreams").compactMap(Self.pipedTrack))
        }
        let (o, base) = try await invidious("/api/v1/playlists/\(id)")
        let j = o as? JSON
        return (j?.str("title") ?? "YouTube", (j?.arr("videos") ?? []).compactMap { Self.invTrack($0, base: base) })
    }
}
