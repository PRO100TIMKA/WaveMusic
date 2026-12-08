import Foundation
import Combine

enum WaveCharacter: String, Codable, CaseIterable, Identifiable {
    case favorite, discover, popular
    var id: String { rawValue }
    var title: String {
        switch self {
        case .favorite: return "Любимое"
        case .discover: return "Незнакомое"
        case .popular: return "Популярное"
        }
    }
    var symbol: String {
        switch self {
        case .favorite: return "heart.fill"
        case .discover: return "sparkle.magnifyingglass"
        case .popular: return "flame.fill"
        }
    }
}

enum WaveMood: String, Codable, CaseIterable, Identifiable {
    case any, energetic, happy, calm, sad
    var id: String { rawValue }
    var title: String {
        switch self {
        case .any: return "Любое"
        case .energetic: return "Бодрое"
        case .happy: return "Весёлое"
        case .calm: return "Спокойное"
        case .sad: return "Грустное"
        }
    }
    var query: String? {
        switch self {
        case .any: return nil
        case .energetic: return "energy hits"
        case .happy: return "happy hits"
        case .calm: return "chill hits"
        case .sad: return "sad songs"
        }
    }
}

enum WaveActivity: String, Codable, CaseIterable, Identifiable {
    case any, wakeup, road, work, workout, sleep
    var id: String { rawValue }
    var title: String {
        switch self {
        case .any: return "Любое"
        case .wakeup: return "Просыпаюсь"
        case .road: return "В дороге"
        case .work: return "Работаю"
        case .workout: return "Тренируюсь"
        case .sleep: return "Засыпаю"
        }
    }
    var query: String? {
        switch self {
        case .any: return nil
        case .wakeup: return "morning vibes"
        case .road: return "road trip"
        case .work: return "focus music"
        case .workout: return "workout"
        case .sleep: return "sleep"
        }
    }
}

enum WaveLanguage: String, Codable, CaseIterable, Identifiable {
    case any, russian, foreign, instrumental
    var id: String { rawValue }
    var title: String {
        switch self {
        case .any: return "Любой"
        case .russian: return "Русский"
        case .foreign: return "Иностранный"
        case .instrumental: return "Без слов"
        }
    }
    var query: String? {
        switch self {
        case .any: return nil
        case .russian: return "русские хиты"
        case .foreign: return "global top hits"
        case .instrumental: return "lofi beats instrumental"
        }
    }
}

struct WaveSettings: Codable, Equatable {
    var character: WaveCharacter = .favorite
    var mood: WaveMood = .any
    var activity: WaveActivity = .any
    var language: WaveLanguage = .any

    var summary: String {
        var parts = [character.title]
        if mood != .any { parts.append(mood.title) }
        if activity != .any { parts.append(activity.title) }
        if language != .any { parts.append(language.title) }
        return parts.joined(separator: " · ")
    }
}

/// «Моя волна»: бесконечный поток под вкус пользователя.
@MainActor
final class WaveController: ObservableObject {
    static let shared = WaveController()

    @Published var settings: WaveSettings {
        didSet {
            if let d = try? JSONEncoder().encode(settings) { UserDefaults.standard.set(d, forKey: "wave.settings") }
        }
    }
    @Published private(set) var isStarting = false
    private var seed: Track?

    private init() {
        if let d = UserDefaults.standard.data(forKey: "wave.settings"),
           let s = try? JSONDecoder().decode(WaveSettings.self, from: d) {
            settings = s
        } else {
            settings = WaveSettings()
        }
    }

    func start(seed: Track? = nil) {
        guard !isStarting else { return }
        self.seed = seed
        isStarting = true
        Task {
            var batch = await nextBatch()
            if let seed {
                batch.removeAll { $0.dedupeKey == seed.dedupeKey }
                batch.insert(seed, at: 0)
            }
            isStarting = false
            guard !batch.isEmpty else {
                PlayerEngine.shared.toast = "Не удалось собрать волну — проверьте интернет"
                return
            }
            PlayerEngine.shared.play(batch, startAt: 0, wave: true)
        }
    }

    func nextBatch() async -> [Track] {
        let lib = LibraryStore.shared
        let recent = Set(lib.history.prefix(40).map(\.dedupeKey))
        let exclude = recent.union(lib.dislikedKeys)
        let seedTrack = PlayerEngine.shared.waveMode ? (PlayerEngine.shared.current ?? seed) : seed
        return await WaveGenerator.batch(settings: settings,
                                         liked: lib.liked.map(\.track),
                                         history: Array(lib.history.prefix(80)),
                                         exclude: exclude,
                                         seed: seedTrack)
    }
}

enum WaveGenerator {
    static func batch(settings: WaveSettings, liked: [Track], history: [Track],
                      exclude: Set<String>, seed: Track?) async -> [Track] {
        let artists = topArtists(liked: liked, history: history)
        var pools: [[Track]] = []

        await withTaskGroup(of: [Track].self) { group in
            if let seed {
                group.addTask { Array(await MusicAggregator.related(to: seed).shuffled().prefix(8)) }
            }
            switch settings.character {
            case .favorite:
                group.addTask { Array(liked.shuffled().prefix(5)) }
                group.addTask { await artistsTop(Array(artists.prefix(10).shuffled().prefix(3))) }
            case .discover:
                group.addTask { await relatedArtistsTracks(Array(artists.prefix(15).shuffled().prefix(3))) }
            case .popular:
                group.addTask { Array(await MusicAggregator.chart().shuffled().prefix(8)) }
                group.addTask { Array(await MusicAggregator.tiktokHits().shuffled().prefix(6)) }
            }
            for q in [settings.mood.query, settings.activity.query, settings.language.query].compactMap({ $0 }) {
                group.addTask { Array(await MusicAggregator.playlistByQuery(q).shuffled().prefix(8)) }
            }
            for await r in group { pools.append(r) }
        }

        var out = MusicAggregator.interleave(pools.map { $0.shuffled() }, limit: 40)
            .filter { !exclude.contains($0.dedupeKey) }
        if out.count < 6 {
            let fallback = await MusicAggregator.chart().shuffled().prefix(15)
            out += fallback.filter { !exclude.contains($0.dedupeKey) }
            out = out.uniqued()
        }
        return Array(out.prefix(20))
    }

    private static func topArtists(liked: [Track], history: [Track]) -> [String] {
        var score: [String: Int] = [:]
        func main(_ a: String) -> String {
            (a.components(separatedBy: CharacterSet(charactersIn: ",&")).first ?? a).trimmingCharacters(in: .whitespaces)
        }
        for t in liked where !t.artist.isEmpty { score[main(t.artist), default: 0] += 3 }
        for t in history where !t.artist.isEmpty { score[main(t.artist), default: 0] += 1 }
        return score.sorted { $0.value > $1.value }.map(\.key)
    }

    private static func artistsTop(_ names: [String]) async -> [Track] {
        var out: [Track] = []
        for n in names {
            guard let id = await DeezerService.shared.artistId(n),
                  let top = try? await DeezerService.shared.artistTop(id, limit: 15) else { continue }
            out += top.shuffled().prefix(4)
        }
        return out
    }

    private static func relatedArtistsTracks(_ names: [String]) async -> [Track] {
        var out: [Track] = []
        for n in names {
            guard let id = await DeezerService.shared.artistId(n),
                  let rel = try? await DeezerService.shared.relatedArtists(id) else { continue }
            for a in rel.shuffled().prefix(3) {
                if let top = try? await DeezerService.shared.artistTop(a, limit: 10) {
                    out += top.shuffled().prefix(2)
                }
            }
        }
        if out.isEmpty {
            out = Array(await MusicAggregator.tiktokHits().shuffled().prefix(10))
        }
        return out
    }
}
