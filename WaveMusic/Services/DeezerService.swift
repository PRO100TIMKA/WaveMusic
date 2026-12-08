import Foundation

/// Deezer — открытый API без ключей: поиск, чарты, жанры, похожие исполнители.
/// Используется как каталог метаданных; полный звук подбирается на SoundCloud/YouTube.
actor DeezerService {
    static let shared = DeezerService()

    private let api = "https://api.deezer.com"
    private var artistIds: [String: String] = [:]

    private func get(_ path: String, _ q: [String: String] = [:]) async throws -> JSON {
        let o = try await HTTP.object(try HTTP.makeURL(api + path, q))
        if o["error"] != nil { throw NetError.badData }
        return o
    }

    static func track(_ j: JSON) -> Track? {
        guard let id = j.str("id"), let title = j.str("title") else { return nil }
        if let type = j.str("type"), type != "track" { return nil }
        if (j["readable"] as? Bool) == false && j["preview"] == nil { return nil }
        let artist = j.dict("artist")
        let album = j.dict("album")
        var meta: [String: String] = [:]
        if let a = artist?.str("id") { meta["artistId"] = a }
        if let a = album?.str("id") { meta["albumId"] = a }
        return Track(source: .deezer, sourceId: id, title: title,
                     artist: artist?.str("name") ?? "",
                     album: album?.str("title"),
                     artworkURL: (album?.str("cover_xl") ?? album?.str("cover_big")).flatMap(URL.init(string:)),
                     duration: j.num("duration") ?? 0,
                     previewURL: j.str("preview").flatMap(URL.init(string:)),
                     meta: meta.isEmpty ? nil : meta)
    }

    func search(_ q: String) async throws -> [Track] {
        try await get("/search", ["q": q, "limit": "30"]).arr("data").compactMap(Self.track)
    }

    func chart(genreId: Int = 0) async throws -> [Track] {
        try await get("/chart/\(genreId)/tracks", ["limit": "100"]).arr("data").compactMap(Self.track)
    }

    func artistId(_ name: String) async -> String? {
        let key = name.lowercased()
        if let c = artistIds[key] { return c }
        guard let o = try? await get("/search/artist", ["q": name, "limit": "1"]),
              let id = o.arr("data").first?.str("id") else { return nil }
        artistIds[key] = id
        return id
    }

    func artistTop(_ id: String, limit: Int = 15) async throws -> [Track] {
        try await get("/artist/\(id)/top", ["limit": "\(limit)"]).arr("data").compactMap(Self.track)
    }

    func relatedArtists(_ id: String) async throws -> [String] {
        try await get("/artist/\(id)/related", ["limit": "20"]).arr("data").compactMap { $0.str("id") }
    }

    struct PlaylistInfo: Sendable { let id: String; let title: String; let count: Int }

    func searchPlaylists(_ q: String) async throws -> [PlaylistInfo] {
        try await get("/search/playlist", ["q": q, "limit": "15"]).arr("data").compactMap { j in
            guard let id = j.str("id"), let t = j.str("title") else { return nil }
            return PlaylistInfo(id: id, title: t, count: j.int("nb_tracks") ?? 0)
        }
    }

    func playlist(_ id: String) async throws -> (title: String, tracks: [Track]) {
        let o = try await get("/playlist/\(id)")
        return (o.str("title") ?? "Deezer", (o.dict("tracks")?.arr("data") ?? []).compactMap(Self.track))
    }

    func album(_ id: String) async throws -> (title: String, tracks: [Track], genre: String?) {
        let o = try await get("/album/\(id)")
        let genre = o.dict("genres")?.arr("data").first?.str("name")
        let cover = o.str("cover_xl").flatMap(URL.init(string:))
        let tracks = (o.dict("tracks")?.arr("data") ?? []).compactMap(Self.track).map { t -> Track in
            var t = t
            if t.artworkURL == nil { t.artworkURL = cover }
            t.genre = genre
            return t
        }
        return (o.str("title") ?? "Deezer", tracks, genre)
    }

    /// Жанр трека через альбом в Deezer (для сортировки «Мне нравится»).
    func genre(for track: Track) async -> String? {
        var albumId = track.source == .deezer ? track.meta?["albumId"] : nil
        if albumId == nil {
            let found = try? await search("\(track.artist) \(track.title)")
            albumId = found?.first?.meta?["albumId"]
        }
        guard let albumId, let a = try? await album(albumId) else { return nil }
        return a.genre
    }
}
