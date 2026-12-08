import Foundation

/// SoundCloud через публичный api-v2 (тот же, что использует сайт).
/// client_id берётся из JS-бандла soundcloud.com и кэшируется.
actor SoundCloudService {
    static let shared = SoundCloudService()

    private let api = "https://api-v2.soundcloud.com"
    private var clientId: String? = UserDefaults.standard.string(forKey: "sc.clientId")

    // MARK: - Base

    private func fetchClientId() async throws -> String {
        let html = String(decoding: try await HTTP.data(URL(string: "https://soundcloud.com/")!), as: UTF8.self)
        let scripts = html.captures("src=\"(https://a-v2\\.sndcdn\\.com/assets/[^\"]+\\.js)\"")
        for s in scripts.reversed() {
            guard let u = URL(string: s), let d = try? await HTTP.data(u) else { continue }
            let js = String(decoding: d, as: UTF8.self)
            if let id = js.firstCapture("client_id\\s*:\\s*\"([a-zA-Z0-9]{32})\"")
                ?? js.firstCapture("client_id=([a-zA-Z0-9]{32})") {
                clientId = id
                UserDefaults.standard.set(id, forKey: "sc.clientId")
                return id
            }
        }
        throw NetError.unavailable("SoundCloud")
    }

    private func get(_ path: String, _ query: [String: String] = [:]) async throws -> Any {
        for attempt in 0..<2 {
            let id: String
            if attempt == 0, let c = clientId { id = c } else { id = try await fetchClientId() }
            var q = query
            q["client_id"] = id
            let url = try HTTP.makeURL(path.hasPrefix("http") ? path : api + path, q)
            do {
                return try await HTTP.any(url)
            } catch NetError.status(let code) where (code == 401 || code == 403) && attempt == 0 {
                clientId = nil
                continue
            }
        }
        throw NetError.unavailable("SoundCloud")
    }

    // MARK: - Mapping

    static func track(_ j: JSON) -> Track? {
        guard let id = j.str("id"), let title = j.str("title") else { return nil }
        let policy = j.str("policy") ?? ""
        if policy == "BLOCK" { return nil }
        let user = j.dict("user")
        let artist = j.dict("publisher_metadata")?.str("artist") ?? user?.str("username") ?? "SoundCloud"
        let art = (j.str("artwork_url") ?? user?.str("avatar_url"))?
            .replacingOccurrences(of: "-large.", with: "-t500x500.")
        var meta: [String: String] = [:]
        if let link = j.str("permalink_url") { meta["url"] = link }
        if policy == "SNIP" { meta["snip"] = "1" }
        return Track(source: .soundcloud,
                     sourceId: id,
                     title: title,
                     artist: artist,
                     artworkURL: art.flatMap(URL.init(string:)),
                     duration: (j.num("full_duration") ?? j.num("duration") ?? 0) / 1000,
                     genre: j.str("genre"),
                     meta: meta.isEmpty ? nil : meta)
    }

    // MARK: - Public

    func search(_ q: String, limit: Int = 30) async throws -> [Track] {
        let o = try await get("/search/tracks", ["q": q, "limit": "\(limit)"]) as? JSON
        return (o?.arr("collection") ?? []).compactMap(Self.track).filter { !$0.isSnippet }
    }

    func related(_ id: String) async throws -> [Track] {
        let o = try await get("/tracks/\(id)/related", ["limit": "25"]) as? JSON
        return (o?.arr("collection") ?? []).compactMap(Self.track).filter { !$0.isSnippet }
    }

    func byGenre(_ tag: String) async throws -> [Track] {
        let o = try await get("/search/tracks", ["q": tag, "filter.genre_or_tag": tag, "limit": "50"]) as? JSON
        return (o?.arr("collection") ?? []).compactMap(Self.track).filter { !$0.isSnippet }
    }

    struct PlaylistInfo: Sendable { let id: String; let title: String; let count: Int }

    func searchPlaylists(_ q: String) async throws -> [PlaylistInfo] {
        let o = try await get("/search/playlists", ["q": q, "limit": "15"]) as? JSON
        return (o?.arr("collection") ?? []).compactMap { j in
            guard let id = j.str("id"), let t = j.str("title") else { return nil }
            return PlaylistInfo(id: id, title: t, count: j.int("track_count") ?? 0)
        }
    }

    func playlistTracks(_ id: String) async throws -> [Track] {
        guard let o = try await get("/playlists/\(id)") as? JSON else { throw NetError.badData }
        return try await tracks(fromPlaylist: o)
    }

    /// Импорт по ссылке на трек или плейлист SoundCloud.
    func resolve(_ link: String) async throws -> (title: String, tracks: [Track]) {
        guard let o = try await get("/resolve", ["url": link]) as? JSON else { throw NetError.badData }
        switch o.str("kind") {
        case "track":
            guard let t = Self.track(o) else { throw NetError.badData }
            return (t.title, [t])
        case "playlist", "system-playlist":
            return (o.str("title") ?? "SoundCloud", try await tracks(fromPlaylist: o))
        default:
            throw NetError.unavailable("Ссылка SoundCloud")
        }
    }

    private func tracks(fromPlaylist o: JSON) async throws -> [Track] {
        let items = o.arr("tracks")
        let order = items.compactMap { $0.str("id") }
        var full: [String: Track] = [:]
        var missing: [String] = []
        for j in items {
            if let t = Self.track(j) { full[t.sourceId] = t } else if let id = j.str("id") { missing.append(id) }
        }
        for chunk in missing.chunked(50) {
            if let arr = try? await get("/tracks", ["ids": chunk.joined(separator: ",")]) as? [JSON] {
                for j in arr { if let t = Self.track(j) { full[t.sourceId] = t } }
            }
        }
        return order.compactMap { full[$0] }
    }

    /// Ссылка на аудио. Предпочтение: progressive mp3 → HLS mp3 → HLS AAC.
    func stream(for id: String) async throws -> RemoteStream {
        guard let t = try await get("/tracks/\(id)") as? JSON else { throw NetError.badData }
        let auth = t.str("track_authorization")
        let transcodings = t.dict("media")?.arr("transcodings") ?? []

        func info(_ j: JSON) -> (proto: String, mime: String) {
            (j.dict("format")?.str("protocol") ?? "", j.dict("format")?.str("mime_type") ?? "")
        }
        func score(_ j: JSON) -> Int {
            let (proto, mime) = info(j)
            if (j["snipped"] as? Bool) == true { return -1 }
            if proto.contains("encrypted") { return -1 }
            let isMP3 = mime.hasPrefix("audio/mpeg")
            let isAAC = mime.contains("mp4") || mime.contains("aac")
            switch proto {
            case "progressive": return isMP3 ? 100 : (isAAC ? 90 : -1)
            case "hls": return isMP3 ? 80 : (isAAC ? 70 : -1)
            default: return -1
            }
        }

        let sorted = transcodings.filter { score($0) > 0 }.sorted { score($0) > score($1) }
        for tr in sorted {
            guard let u = tr.str("url") else { continue }
            var q: [String: String] = [:]
            if let auth { q["track_authorization"] = auth }
            guard let r = try? await get(u, q) as? JSON,
                  let s = r.str("url"), let su = URL(string: s) else { continue }
            let (proto, mime) = info(tr)
            if proto == "progressive" {
                return .file(su, ext: mime.hasPrefix("audio/mpeg") ? "mp3" : "m4a")
            }
            return .hls(su)
        }
        throw NetError.unavailable("Поток SoundCloud")
    }
}
