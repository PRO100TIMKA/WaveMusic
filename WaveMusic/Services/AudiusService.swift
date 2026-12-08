import Foundation

/// Audius — открытая децентрализованная площадка с полными треками и открытым API.
actor AudiusService {
    static let shared = AudiusService()

    private let app = "WaveMusic"
    private var host: String?

    private func base() async -> String {
        if let host { return host }
        var h = "https://api.audius.co/v1"
        if let o = try? await HTTP.object(URL(string: "https://api.audius.co")!, timeout: 8),
           let list = o["data"] as? [String], let pick = list.randomElement() {
            h = pick + "/v1"
        }
        host = h
        return h
    }

    private func get(_ path: String, _ query: [String: String] = [:]) async throws -> [JSON] {
        var q = query
        q["app_name"] = app
        let b = await base()
        do {
            return try await HTTP.object(try HTTP.makeURL(b + path, q)).arr("data")
        } catch {
            host = nil // попробуем другой узел в следующий раз
            throw error
        }
    }

    static func track(_ j: JSON) -> Track? {
        guard let id = j.str("id"), let title = j.str("title") else { return nil }
        if (j["is_streamable"] as? Bool) == false { return nil }
        let art = j.dict("artwork")?.str("480x480") ?? j.dict("artwork")?.str("1000x1000")
        var meta: [String: String] = [:]
        if let p = j.str("permalink") { meta["url"] = "https://audius.co" + p }
        return Track(source: .audius, sourceId: id, title: title,
                     artist: j.dict("user")?.str("name") ?? "Audius",
                     artworkURL: art.flatMap(URL.init(string:)),
                     duration: j.num("duration") ?? 0,
                     genre: j.str("genre"),
                     meta: meta.isEmpty ? nil : meta)
    }

    func search(_ q: String) async throws -> [Track] {
        try await get("/tracks/search", ["query": q]).compactMap(Self.track)
    }

    func trending(genre: String?) async throws -> [Track] {
        var q: [String: String] = [:]
        if let genre { q["genre"] = genre }
        return try await get("/tracks/trending", q).compactMap(Self.track)
    }

    func streamURL(_ id: String) async -> URL? {
        let b = await base()
        return URL(string: "\(b)/tracks/\(id)/stream?app_name=\(app)")
    }
}
