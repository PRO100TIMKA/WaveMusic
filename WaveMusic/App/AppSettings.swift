import Foundation

enum AppSettings {
    static let pipedKey = "sources.piped"
    static let invidiousKey = "sources.invidious"
    static let spotifyIdKey = "spotify.clientId"
    static let spotifySecretKey = "spotify.secret"
    static let priorityKey = "playback.priority"
    static let cacheLimitKey = "storage.cacheLimitMB"
    static let recentSearchKey = "search.recent"

    static let defaultPriority = "soundcloud,youtube,audius"

    /// Публичные зеркала YouTube. Аудио идёт через их прокси, поэтому
    /// замедление YouTube в России на них не влияет. Список можно менять в настройках.
    static let defaultPiped = [
        "https://pipedapi.kavin.rocks",
        "https://pipedapi.adminforge.de",
        "https://api.piped.private.coffee",
        "https://pipedapi.reallyaweso.me",
        "https://pipedapi.leptons.xyz",
        "https://piped-api.lunar.icu",
    ].joined(separator: "\n")

    static let defaultInvidious = [
        "https://inv.nadeko.net",
        "https://invidious.nerdvpn.de",
        "https://yewtu.be",
        "https://invidious.privacyredirect.com",
    ].joined(separator: "\n")

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            pipedKey: defaultPiped,
            invidiousKey: defaultInvidious,
            priorityKey: defaultPriority,
            cacheLimitKey: 1024,
        ])
    }

    static var pipedInstances: [String] { lines(pipedKey) }
    static var invidiousInstances: [String] { lines(invidiousKey) }

    static var playbackPriority: [MusicSource] {
        let raw = UserDefaults.standard.string(forKey: priorityKey) ?? defaultPriority
        let list = raw.split(separator: ",").compactMap { MusicSource(rawValue: String($0)) }
        return list.isEmpty ? [.soundcloud, .youtube, .audius] : list
    }

    static var cacheLimitBytes: Int64 {
        Int64(max(UserDefaults.standard.integer(forKey: cacheLimitKey), 256)) * 1_000_000
    }

    static var spotifyConfigured: Bool {
        let d = UserDefaults.standard
        return !(d.string(forKey: spotifyIdKey) ?? "").isEmpty && !(d.string(forKey: spotifySecretKey) ?? "").isEmpty
    }

    private static func lines(_ key: String) -> [String] {
        (UserDefaults.standard.string(forKey: key) ?? "")
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .map { $0.hasSuffix("/") ? String($0.dropLast()) : $0 }
            .filter { $0.hasPrefix("http") }
    }
}
