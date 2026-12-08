import Foundation

/// Чарты Apple Music через публичный RSS (без ключей).
enum AppleCharts {
    static func mostPlayed(_ country: String, limit: Int = 50) async throws -> [Track] {
        let url = URL(string: "https://rss.applemarketingtools.com/api/v2/\(country)/music/most-played/\(limit)/songs.json")!
        let o = try await HTTP.object(url)
        return (o.dict("feed")?.arr("results") ?? []).compactMap { j in
            guard let id = j.str("id"), let name = j.str("name") else { return nil }
            let art = j.str("artworkUrl100")?.replacingOccurrences(of: "100x100bb", with: "600x600bb")
            let genre = j.arr("genres").compactMap { $0.str("name") }.first { $0 != "Music" && $0 != "Музыка" }
            var meta: [String: String] = [:]
            if let u = j.str("url") { meta["url"] = u }
            return Track(source: .apple, sourceId: id, title: name,
                         artist: j.str("artistName") ?? "",
                         artworkURL: art.flatMap(URL.init(string:)),
                         genre: genre,
                         meta: meta.isEmpty ? nil : meta)
        }
    }
}

/// Spotify Web API (по желанию): поиск и импорт плейлистов.
/// Нужны свои Client ID / Secret с developer.spotify.com — вводятся в настройках.
actor SpotifyService {
    static let shared = SpotifyService()

    private var token: String?
    private var expiry = Date.distantPast

    private func accessToken() async throws -> String {
        if let token, Date() < expiry { return token }
        let d = UserDefaults.standard
        let id = d.string(forKey: AppSettings.spotifyIdKey) ?? ""
        let secret = d.string(forKey: AppSettings.spotifySecretKey) ?? ""
        guard !id.isEmpty, !secret.isEmpty else { throw NetError.unavailable("Spotify (нет ключей)") }
        let cred = Data("\(id):\(secret)".utf8).base64EncodedString()
        let data = try await HTTP.data(URL(string: "https://accounts.spotify.com/api/token")!,
                                       method: "POST",
                                       headers: ["Authorization": "Basic \(cred)",
                                                 "Content-Type": "application/x-www-form-urlencoded"],
                                       body: Data("grant_type=client_credentials".utf8))
        guard let o = try JSONSerialization.jsonObject(with: data) as? JSON,
              let t = o.str("access_token") else { throw NetError.badData }
        token = t
        expiry = Date().addingTimeInterval((o.num("expires_in") ?? 3600) - 60)
        return t
    }

    private func get(_ urlString: String, _ q: [String: String] = [:]) async throws -> JSON {
        let t = try await accessToken()
        return try await HTTP.object(try HTTP.makeURL(urlString, q), headers: ["Authorization": "Bearer \(t)"])
    }

    static func track(_ j: JSON) -> Track? {
        guard let id = j.str("id"), let name = j.str("name") else { return nil }
        let artists = j.arr("artists").compactMap { $0.str("name") }.joined(separator: ", ")
        let album = j.dict("album")
        return Track(source: .spotify, sourceId: id, title: name, artist: artists,
                     album: album?.str("name"),
                     artworkURL: album?.arr("images").first?.str("url").flatMap(URL.init(string:)),
                     duration: (j.num("duration_ms") ?? 0) / 1000,
                     previewURL: j.str("preview_url").flatMap(URL.init(string:)))
    }

    func search(_ q: String) async throws -> [Track] {
        let o = try await get("https://api.spotify.com/v1/search", ["q": q, "type": "track", "limit": "25"])
        return (o.dict("tracks")?.arr("items") ?? []).compactMap(Self.track)
    }

    func playlist(_ id: String) async throws -> (title: String, tracks: [Track]) {
        let meta = try await get("https://api.spotify.com/v1/playlists/\(id)", ["fields": "name"])
        var tracks: [Track] = []
        var next: String? = "https://api.spotify.com/v1/playlists/\(id)/tracks?limit=100"
        while let n = next, tracks.count < 2000 {
            let page = try await get(n)
            tracks += page.arr("items").compactMap { $0.dict("track").flatMap(Self.track) }
            next = page.str("next")
        }
        return (meta.str("name") ?? "Spotify", tracks)
    }

    func album(_ id: String) async throws -> (title: String, tracks: [Track]) {
        let o = try await get("https://api.spotify.com/v1/albums/\(id)")
        let cover = o.arr("images").first?.str("url").flatMap(URL.init(string:))
        let tracks = (o.dict("tracks")?.arr("items") ?? []).compactMap(Self.track).map { t -> Track in
            var t = t
            t.artworkURL = t.artworkURL ?? cover
            return t
        }
        return (o.str("name") ?? "Spotify", tracks)
    }
}

/// Импорт публичных плейлистов и альбомов из Яндекс Музыки.
enum YandexImporter {
    private static let api = "https://api.music.yandex.net"

    static func importLink(_ s: String) async throws -> (title: String, tracks: [Track]) {
        if let g = s.firstGroups("users/([^/?#]+)/playlists/(\\d+)"), g.count == 2 {
            let o = try await HTTP.object(try HTTP.makeURL("\(api)/users/\(g[0])/playlists/\(g[1])", ["rich-tracks": "true"]))
            return parsePlaylist(o.dict("result"))
        }
        if let uuid = s.firstCapture("playlists/([A-Za-z0-9.\\-]{8,})") {
            let o = try await HTTP.object(try HTTP.makeURL("\(api)/playlist/\(uuid)", ["rich-tracks": "true"]))
            return parsePlaylist(o.dict("result"))
        }
        if let albumId = s.firstCapture("album/(\\d+)") {
            let o = try await HTTP.object(URL(string: "\(api)/albums/\(albumId)/with-tracks")!)
            let r = o.dict("result")
            let volumes = (r?["volumes"] as? [[JSON]]) ?? []
            return (r?.str("title") ?? "Альбом", volumes.flatMap { $0 }.compactMap(track))
        }
        throw NetError.unavailable("Ссылка Яндекс Музыки")
    }

    private static func parsePlaylist(_ r: JSON?) -> (title: String, tracks: [Track]) {
        let tracks = (r?.arr("tracks") ?? []).compactMap { $0.dict("track").flatMap(track) }
        return (r?.str("title") ?? "Яндекс Музыка", tracks)
    }

    static func track(_ j: JSON) -> Track? {
        guard let id = j.str("id"), var title = j.str("title") else { return nil }
        if let v = j.str("version") { title += " (\(v))" }
        let artists = j.arr("artists").compactMap { $0.str("name") }.joined(separator: ", ")
        let cover = j.str("coverUri").map { "https://" + $0.replacingOccurrences(of: "%%", with: "400x400") }
        let genre = j.arr("albums").first?.str("genre")
        return Track(source: .yandex, sourceId: id, title: title, artist: artists,
                     album: j.arr("albums").first?.str("title"),
                     artworkURL: cover.flatMap(URL.init(string:)),
                     duration: (j.num("durationMs") ?? 0) / 1000,
                     genre: genre)
    }
}
