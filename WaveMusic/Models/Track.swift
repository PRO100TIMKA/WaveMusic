import Foundation

/// Площадка, откуда пришёл трек.
enum MusicSource: String, Codable, CaseIterable, Identifiable, Sendable {
    case youtube, soundcloud, audius, spotify, deezer, apple, yandex, local

    var id: String { rawValue }

    var title: String {
        switch self {
        case .youtube: return "YouTube Music"
        case .soundcloud: return "SoundCloud"
        case .audius: return "Audius"
        case .spotify: return "Spotify"
        case .deezer: return "Deezer"
        case .apple: return "Apple Music"
        case .yandex: return "Яндекс Музыка"
        case .local: return "Локальный файл"
        }
    }

    var short: String {
        switch self {
        case .youtube: return "YT"
        case .soundcloud: return "SC"
        case .audius: return "AU"
        case .spotify: return "SP"
        case .deezer: return "DZ"
        case .apple: return "AM"
        case .yandex: return "YA"
        case .local: return "FILE"
        }
    }

    /// Площадки, с которых можно получить полноценный аудиопоток.
    var hasFullStreams: Bool { [.youtube, .soundcloud, .audius].contains(self) }
}

struct Track: Codable, Identifiable, Hashable, Sendable {
    var source: MusicSource
    var sourceId: String
    var title: String
    var artist: String
    var album: String? = nil
    var artworkURL: URL? = nil
    var duration: TimeInterval = 0
    var genre: String? = nil
    var previewURL: URL? = nil
    var meta: [String: String]? = nil

    var id: String { "\(source.rawValue):\(sourceId)" }

    /// Ключ для удаления дублей одного и того же трека с разных площадок.
    var dedupeKey: String {
        let mainArtist = artist
            .components(separatedBy: CharacterSet(charactersIn: ",&"))
            .first ?? artist
        return Track.normalize(mainArtist) + "|" + Track.normalize(title)
    }

    var isSnippet: Bool { meta?["snip"] != nil }

    var shareURL: URL? {
        switch source {
        case .youtube: return URL(string: "https://music.youtube.com/watch?v=\(sourceId)")
        case .soundcloud: return meta?["url"].flatMap(URL.init(string:))
        case .deezer: return URL(string: "https://www.deezer.com/track/\(sourceId)")
        case .spotify: return URL(string: "https://open.spotify.com/track/\(sourceId)")
        case .audius: return meta?["url"].flatMap(URL.init(string:))
        case .yandex: return URL(string: "https://music.yandex.ru/track/\(sourceId)")
        case .apple: return meta?["url"].flatMap(URL.init(string:))
        case .local: return nil
        }
    }

    static func normalize(_ s: String) -> String {
        var t = s.lowercased()
        t = t.replacingOccurrences(of: "\\([^)]*\\)|\\[[^\\]]*\\]", with: " ", options: .regularExpression)
        t = t.replacingOccurrences(of: "\\b(feat|ft|prod)\\b\\.?.*$", with: " ", options: .regularExpression)
        t = t.replacingOccurrences(of: "[^\\p{L}\\p{N}]+", with: " ", options: .regularExpression)
        return t.trimmingCharacters(in: .whitespaces)
    }
}

struct LikedTrack: Codable, Identifiable, Hashable {
    var track: Track
    var date: Date
    var id: String { track.id }
}

struct UserPlaylist: Codable, Identifiable, Hashable {
    var id = UUID()
    var title: String
    var tracks: [Track]
    var created = Date()
    var source: MusicSource? = nil
}

struct TrackListRoute: Hashable {
    let title: String
    let tracks: [Track]
}

enum RemoteStream: Sendable {
    case file(URL, ext: String)
    case hls(URL)
}

extension TimeInterval {
    var mmss: String {
        guard isFinite, self > 0 else { return "0:00" }
        let s = Int(self.rounded())
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

extension Array {
    func chunked(_ size: Int) -> [[Element]] {
        stride(from: 0, to: count, by: size).map { Array(self[$0..<Swift.min($0 + size, count)]) }
    }
}

extension Array where Element == Track {
    func uniqued() -> [Track] {
        var seen = Set<String>()
        return filter { seen.insert($0.dedupeKey).inserted }
    }
}
