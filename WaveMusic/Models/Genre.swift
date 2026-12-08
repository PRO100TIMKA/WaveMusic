import Foundation

struct Genre: Identifiable, Hashable {
    let id: String
    let name: String
    let symbol: String
    let colors: [UInt32]
    var deezerId: Int? = nil
    var scTag: String? = nil
    var audius: String? = nil
    var playlistQuery: String? = nil

    static let all: [Genre] = [
        Genre(id: "pop", name: "Поп", symbol: "sparkles", colors: [0xFF4F8B, 0xFF9A62], deezerId: 132, scTag: "Pop", audius: "Pop"),
        Genre(id: "hiphop", name: "Хип-хоп", symbol: "music.mic", colors: [0x7B2FF7, 0xF107A3], deezerId: 116, scTag: "Hip-hop & Rap", audius: "Hip-Hop/Rap"),
        Genre(id: "phonk", name: "Фонк", symbol: "car.fill", colors: [0x3A0CA3, 0xF72585], scTag: "Phonk", playlistQuery: "phonk"),
        Genre(id: "rus", name: "Русская музыка", symbol: "star.fill", colors: [0xE63946, 0x457B9D], playlistQuery: "русские хиты"),
        Genre(id: "electronic", name: "Электроника", symbol: "waveform", colors: [0x00C9FF, 0x92FE9D], deezerId: 106, scTag: "Electronic", audius: "Electronic"),
        Genre(id: "dance", name: "Танцевальная", symbol: "figure.dance", colors: [0xF83600, 0xF9D423], deezerId: 113, scTag: "Dance & EDM", audius: "House"),
        Genre(id: "rock", name: "Рок", symbol: "guitars.fill", colors: [0x434343, 0xC31432], deezerId: 152, scTag: "Rock", audius: "Rock"),
        Genre(id: "rnb", name: "R&B и соул", symbol: "heart.fill", colors: [0x8E2DE2, 0x4A00E0], deezerId: 165, scTag: "R&B & Soul", audius: "R&B/Soul"),
        Genre(id: "alt", name: "Инди и альтернатива", symbol: "leaf.fill", colors: [0x11998E, 0x38EF7D], deezerId: 85, scTag: "Alternative Rock", audius: "Alternative"),
        Genre(id: "lofi", name: "Lo-Fi и чилл", symbol: "cloud.moon.fill", colors: [0x355C7D, 0xC06C84], scTag: "Lo-fi", audius: "Lo-Fi", playlistQuery: "lofi chill"),
        Genre(id: "metal", name: "Метал", symbol: "bolt.fill", colors: [0x232526, 0x6D6D6D], deezerId: 464, scTag: "Metal", audius: "Metal"),
        Genre(id: "jazz", name: "Джаз и блюз", symbol: "music.quarternote.3", colors: [0xB79891, 0x94716B], deezerId: 129, scTag: "Jazz & Blues", audius: "Jazz"),
        Genre(id: "classical", name: "Классика", symbol: "pianokeys", colors: [0x757F9A, 0xD7DDE8], deezerId: 98, scTag: "Classical", audius: "Classical"),
        Genre(id: "latin", name: "Латино", symbol: "sun.max.fill", colors: [0xF7971E, 0xFFD200], deezerId: 197, scTag: "Latin", audius: "Latin"),
        Genre(id: "reggae", name: "Регги", symbol: "sun.haze.fill", colors: [0x009245, 0xFCEE21], deezerId: 144, scTag: "Reggae", audius: "Reggae"),
        Genre(id: "soundtrack", name: "Саундтреки", symbol: "film.fill", colors: [0x0F2027, 0x2C5364], deezerId: 173, scTag: "Soundtrack", audius: "Soundtrack"),
    ]
}

/// Приводит «сырые» жанры с разных площадок к одному названию.
enum GenreCatalog {
    static let other = "Другое"

    static func canonical(_ raw: String?) -> String {
        guard let raw, !raw.isEmpty else { return other }
        let s = raw.lowercased()
        let rules: [(String, [String])] = [
            ("Фонк", ["phonk"]),
            ("Хип-хоп", ["hip", "rap", "trap", "drill", "рэп", "хип"]),
            ("Lo-Fi", ["lo-fi", "lofi", "chill", "ambient", "downtempo"]),
            ("R&B", ["r&b", "rnb", "soul", "funk"]),
            ("Электроника", ["electro", "edm", "house", "techno", "dance", "trance", "dubstep", "drum", "bass", "disco", "hyperpop"]),
            ("Метал", ["metal", "core"]),
            ("Рок", ["rock", "punk", "grunge"]),
            ("Инди", ["indie", "alternative", "альтернатив"]),
            ("Джаз", ["jazz", "blues"]),
            ("Классика", ["classical", "orchestra", "piano"]),
            ("Латино", ["latin", "reggaeton", "brazil", "funk carioca"]),
            ("Регги", ["reggae", "dancehall"]),
            ("Саундтреки", ["soundtrack", "film", "games", "score"]),
            ("Фолк", ["folk", "country", "acoustic"]),
            ("Поп", ["pop", "поп", "эстрада"]),
        ]
        for (name, keys) in rules where keys.contains(where: { s.contains($0) }) {
            return name
        }
        return other
    }
}
