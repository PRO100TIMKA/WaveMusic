import Foundation

enum SearchScope: String, CaseIterable, Identifiable {
    case all, youtube, soundcloud, spotify, deezer, audius
    var id: String { rawValue }
    var title: String {
        switch self {
        case .all: return "Везде"
        case .youtube: return "YouTube"
        case .soundcloud: return "SoundCloud"
        case .spotify: return "Spotify"
        case .deezer: return "Deezer"
        case .audius: return "Audius"
        }
    }
}

/// Объединяет каталоги всех площадок.
enum MusicAggregator {

    // MARK: - Search

    static func search(_ q: String, scope: SearchScope) async -> [Track] {
        let sources: [SearchScope] = scope == .all ? [.youtube, .soundcloud, .spotify, .deezer, .audius] : [scope]
        var results: [SearchScope: [Track]] = [:]
        await withTaskGroup(of: (SearchScope, [Track]).self) { group in
            for s in sources {
                group.addTask { (s, (try? await searchOne(q, in: s)) ?? []) }
            }
            for await r in group { results[r.0] = r.1 }
        }
        if scope != .all { return results[scope] ?? [] }
        return interleave(sources.map { results[$0] ?? [] }, limit: 100)
    }

    static func searchOne(_ q: String, in scope: SearchScope) async throws -> [Track] {
        switch scope {
        case .youtube: return try await YouTubeService.shared.search(q)
        case .soundcloud: return try await SoundCloudService.shared.search(q)
        case .spotify:
            guard AppSettings.spotifyConfigured else { return [] }
            return try await SpotifyService.shared.search(q)
        case .deezer: return try await DeezerService.shared.search(q)
        case .audius: return try await AudiusService.shared.search(q)
        case .all: return await search(q, scope: .all)
        }
    }

    /// Чередует результаты разных площадок и убирает дубли.
    static func interleave(_ lists: [[Track]], limit: Int = 60) -> [Track] {
        var out: [Track] = []
        var seen = Set<String>()
        let maxLen = lists.map(\.count).max() ?? 0
        for i in 0..<maxLen {
            for l in lists where i < l.count {
                let t = l[i]
                if seen.insert(t.dedupeKey).inserted { out.append(t) }
            }
        }
        return Array(out.prefix(limit))
    }

    // MARK: - Home / charts

    static func tiktokHits() async -> [Track] {
        if let pls = try? await DeezerService.shared.searchPlaylists("tiktok hits"),
           let p = pls.first(where: { $0.count >= 25 && $0.title.lowercased().contains("tiktok") }) ?? pls.first,
           let r = try? await DeezerService.shared.playlist(p.id), !r.tracks.isEmpty {
            return r.tracks.uniqued()
        }
        if let pls = try? await SoundCloudService.shared.searchPlaylists("tiktok trends"),
           let p = pls.first(where: { $0.count >= 15 }) ?? pls.first,
           let t = try? await SoundCloudService.shared.playlistTracks(p.id), !t.isEmpty {
            return t.uniqued()
        }
        if let r = try? await YouTubeService.shared.search("tiktok viral songs") { return r }
        return []
    }

    static func chart() async -> [Track] {
        if let r = try? await DeezerService.shared.chart(), !r.isEmpty { return r }
        return (try? await AppleCharts.mostPlayed("us", limit: 100)) ?? []
    }

    static func genreTracks(_ g: Genre) async -> [Track] {
        if let id = g.deezerId, let r = try? await DeezerService.shared.chart(genreId: id), !r.isEmpty {
            return r.map { item -> Track in
                var t = item
                t.genre = g.name
                return t
            }
        }
        if let q = g.playlistQuery {
            let r = await playlistByQuery(q)
            if !r.isEmpty {
                return r.map { item -> Track in
                    var t = item
                    t.genre = t.genre ?? g.name
                    return t
                }
            }
        }
        if let tag = g.scTag, let r = try? await SoundCloudService.shared.byGenre(tag), !r.isEmpty { return r }
        if let a = g.audius, let r = try? await AudiusService.shared.trending(genre: a) { return r }
        return []
    }

    /// Треки из подходящего тематического плейлиста (Deezer → SoundCloud).
    static func playlistByQuery(_ q: String) async -> [Track] {
        if let pls = try? await DeezerService.shared.searchPlaylists(q), !pls.isEmpty {
            let pick = pls.filter { $0.count >= 20 }.prefix(5).randomElement() ?? pls[0]
            if let r = try? await DeezerService.shared.playlist(pick.id), !r.tracks.isEmpty { return r.tracks }
        }
        if let pls = try? await SoundCloudService.shared.searchPlaylists(q), !pls.isEmpty {
            let pick = pls.filter { $0.count >= 10 }.prefix(5).randomElement() ?? pls[0]
            if let t = try? await SoundCloudService.shared.playlistTracks(pick.id) { return t }
        }
        return []
    }

    // MARK: - Related (для «Моей волны»)

    static func related(to t: Track) async -> [Track] {
        switch t.source {
        case .soundcloud where !t.isSnippet:
            if let r = try? await SoundCloudService.shared.related(t.sourceId), !r.isEmpty { return r }
        case .youtube:
            if let r = try? await YouTubeService.shared.related(t.sourceId), !r.isEmpty { return r }
        default:
            break
        }
        let mainArtist = t.artist.components(separatedBy: CharacterSet(charactersIn: ",&")).first ?? t.artist
        let artistId: String?
        if let a = t.meta?["artistId"], t.source == .deezer { artistId = a } else { artistId = await DeezerService.shared.artistId(mainArtist) }
        guard let artistId else { return [] }
        var out: [Track] = []
        if let rel = try? await DeezerService.shared.relatedArtists(artistId) {
            for a in rel.shuffled().prefix(3) {
                if let top = try? await DeezerService.shared.artistTop(a, limit: 10) {
                    out += top.shuffled().prefix(3)
                }
            }
        }
        if let own = try? await DeezerService.shared.artistTop(artistId, limit: 10) {
            out += own.shuffled().prefix(2)
        }
        return out.shuffled()
    }

    // MARK: - Import

    static func importPlaylist(_ link: String) async throws -> (title: String, tracks: [Track], source: MusicSource) {
        let s = link.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.contains("soundcloud.com") {
            let r = try await SoundCloudService.shared.resolve(s)
            return (r.title, r.tracks, .soundcloud)
        }
        if s.contains("spotify.com") {
            guard AppSettings.spotifyConfigured else { throw NetError.unavailable("Spotify: добавьте ключи в настройках") }
            if let id = s.firstCapture("playlist/([A-Za-z0-9]+)") {
                let r = try await SpotifyService.shared.playlist(id)
                return (r.title, r.tracks, .spotify)
            }
            if let id = s.firstCapture("album/([A-Za-z0-9]+)") {
                let r = try await SpotifyService.shared.album(id)
                return (r.title, r.tracks, .spotify)
            }
        }
        if s.contains("youtube.com") || s.contains("youtu.be") {
            if let id = s.firstCapture("list=([A-Za-z0-9_-]+)") {
                let r = try await YouTubeService.shared.playlist(id)
                return (r.title, r.tracks, .youtube)
            }
        }
        if s.contains("deezer.com") {
            if let id = s.firstCapture("playlist/(\\d+)") {
                let r = try await DeezerService.shared.playlist(id)
                return (r.title, r.tracks, .deezer)
            }
            if let id = s.firstCapture("album/(\\d+)") {
                let r = try await DeezerService.shared.album(id)
                return (r.title, r.tracks, .deezer)
            }
        }
        if s.contains("yandex") {
            let r = try await YandexImporter.importLink(s)
            return (r.title, r.tracks, .yandex)
        }
        throw NetError.unavailable("Ссылка не распознана")
    }
}

/// Проверка доступности площадок напрямую (без VPN).
enum SourceHealth {
    struct Result: Identifiable {
        let id = UUID()
        let name: String
        let ok: Bool
        let ms: Int
        let order: Int
    }

    static func checkAll() async -> [Result] {
        let checks: [(String, () async throws -> Int)] = [
            ("SoundCloud", { try await SoundCloudService.shared.search("hit", limit: 3).count }),
            ("YouTube (зеркала)", { try await YouTubeService.shared.search("hit").count }),
            ("Audius", { try await AudiusService.shared.search("hit").count }),
            ("Deezer (каталог)", { try await DeezerService.shared.chart().count }),
            ("Apple (чарты)", { try await AppleCharts.mostPlayed("us", limit: 10).count }),
            ("Spotify (по ключам)", {
                guard AppSettings.spotifyConfigured else { return 0 }
                return try await SpotifyService.shared.search("hit").count
            }),
        ]
        var out: [Result] = []
        await withTaskGroup(of: Result.self) { group in
            for (i, c) in checks.enumerated() {
                group.addTask {
                    let start = Date()
                    let count = (try? await c.1()) ?? 0
                    return Result(name: c.0, ok: count > 0, ms: Int(Date().timeIntervalSince(start) * 1000), order: i)
                }
            }
            for await r in group { out.append(r) }
        }
        return out.sorted { $0.order < $1.order }
    }
}
