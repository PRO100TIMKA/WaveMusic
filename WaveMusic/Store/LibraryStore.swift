import Foundation
import UIKit
import Combine
import AVFoundation

/// Коллекция пользователя: «Мне нравится», загрузки, история, плейлисты.
@MainActor
final class LibraryStore: ObservableObject {
    static let shared = LibraryStore()

    @Published private(set) var liked: [LikedTrack] = []
    @Published private(set) var downloads: [Track] = []
    @Published private(set) var history: [Track] = []
    @Published private(set) var playlists: [UserPlaylist] = []
    @Published private(set) var dislikedKeys: Set<String> = []
    @Published private(set) var downloading: Set<String> = []

    private var likedIds = Set<String>()
    private var downloadIds = Set<String>()
    private var saveTask: Task<Void, Never>?

    private struct Snapshot: Codable {
        var liked: [LikedTrack]
        var downloads: [Track]
        var history: [Track]
        var playlists: [UserPlaylist]
        var disliked: [String]
    }

    private var fileURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("library.json")
    }

    private init() { load() }

    // MARK: - Likes

    func isLiked(_ t: Track) -> Bool { likedIds.contains(t.id) }

    func toggleLike(_ t: Track) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        if likedIds.contains(t.id) {
            liked.removeAll { $0.id == t.id }
            likedIds.remove(t.id)
        } else {
            liked.insert(LikedTrack(track: t, date: Date()), at: 0)
            likedIds.insert(t.id)
            dislikedKeys.remove(t.dedupeKey)
            enrichGenre(t)
        }
        scheduleSave()
    }

    func dislike(_ t: Track) {
        dislikedKeys.insert(t.dedupeKey)
        if likedIds.contains(t.id) {
            liked.removeAll { $0.id == t.id }
            likedIds.remove(t.id)
        }
        scheduleSave()
    }

    /// Жанр нужен для фильтра в «Мне нравится» — подтягиваем его из Deezer, если площадка не отдала.
    private func enrichGenre(_ t: Track) {
        guard GenreCatalog.canonical(t.genre) == GenreCatalog.other else { return }
        Task {
            guard let g = await DeezerService.shared.genre(for: t) else { return }
            if let i = liked.firstIndex(where: { $0.id == t.id }) {
                liked[i].track.genre = g
                scheduleSave()
            }
        }
    }

    // MARK: - Downloads

    func isDownloaded(_ t: Track) -> Bool { downloadIds.contains(t.id) }

    func download(_ t: Track) {
        guard !downloadIds.contains(t.id), !downloading.contains(t.id) else { return }
        downloading.insert(t.id)
        Task {
            do {
                let cached = try await StreamResolver.shared.localFile(for: t)
                let dest = Storage.downloadsDir
                    .appendingPathComponent(Storage.safeName(t.id))
                    .appendingPathExtension(cached.pathExtension)
                if cached.standardizedFileURL != dest.standardizedFileURL {
                    try? FileManager.default.removeItem(at: dest)
                    try FileManager.default.copyItem(at: cached, to: dest)
                }
                downloads.insert(t, at: 0)
                downloadIds.insert(t.id)
                scheduleSave()
            } catch {
                PlayerEngine.shared.toast = "Не удалось скачать «\(t.title)»"
            }
            downloading.remove(t.id)
        }
    }

    func downloadAll(_ tracks: [Track]) {
        let todo = tracks.filter { !downloadIds.contains($0.id) }
        guard !todo.isEmpty else { return }
        PlayerEngine.shared.toast = "Скачиваем \(todo.count) треков"
        Task {
            for t in todo {
                download(t)
                // по 2 параллельно, чтобы не забивать канал
                while downloading.count >= 2 { try? await Task.sleep(nanoseconds: 300_000_000) }
            }
        }
    }

    func removeDownload(_ t: Track) {
        if let f = Storage.existingFile(for: t, in: Storage.downloadsDir) {
            try? FileManager.default.removeItem(at: f)
        }
        downloads.removeAll { $0.id == t.id }
        downloadIds.remove(t.id)
        scheduleSave()
    }

    func importLocalFiles(_ urls: [URL]) {
        Task {
            var added = 0
            let artDir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("Artworks", isDirectory: true)
            try? FileManager.default.createDirectory(at: artDir, withIntermediateDirectories: true)

            for url in urls {
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }

                let ext = url.pathExtension.lowercased()
                guard Storage.audioExts.contains(ext) else { continue }
                let sid = UUID().uuidString.lowercased()
                let trackId = "local:\(sid)"
                let dest = Storage.downloadsDir
                    .appendingPathComponent(Storage.safeName(trackId))
                    .appendingPathExtension(ext)
                do {
                    try? FileManager.default.removeItem(at: dest)
                    try FileManager.default.copyItem(at: url, to: dest)
                } catch {
                    continue
                }

                let asset = AVURLAsset(url: dest)
                let dur = (try? await asset.load(.duration).seconds) ?? 0
                let meta = (try? await asset.load(.commonMetadata)) ?? []
                var title: String?
                var artist: String?
                var album: String?
                var genre: String?
                var artURL: URL?

                for item in meta {
                    switch item.commonKey {
                    case .commonKeyTitle: title = try? await item.load(.stringValue)
                    case .commonKeyArtist: artist = try? await item.load(.stringValue)
                    case .commonKeyAlbumName: album = try? await item.load(.stringValue)
                    case .commonKeyType: genre = try? await item.load(.stringValue)
                    case .commonKeyArtwork:
                        if let data = try? await item.load(.dataValue), UIImage(data: data) != nil {
                            let f = artDir.appendingPathComponent("\(sid).jpg")
                            try? data.write(to: f)
                            artURL = f
                        }
                    default: break
                    }
                }

                let fallbackName = url.deletingPathExtension().lastPathComponent
                let parts = fallbackName.components(separatedBy: " - ")
                let finalArtist = artist ?? (parts.count >= 2 ? parts[0].trimmingCharacters(in: .whitespaces) : "Локальный трек")
                let finalTitle = title ?? (parts.count >= 2 ? parts.dropFirst().joined(separator: " - ").trimmingCharacters(in: .whitespaces) : fallbackName)

                let track = Track(
                    source: .local,
                    sourceId: sid,
                    title: finalTitle,
                    artist: finalArtist,
                    album: album,
                    artworkURL: artURL,
                    duration: dur.isFinite ? dur : 0,
                    genre: genre
                )
                downloads.insert(track, at: 0)
                downloadIds.insert(track.id)
                added += 1
            }
            if added > 0 {
                scheduleSave()
                PlayerEngine.shared.toast = "Импортировано треков: \(added)"
            }
        }
    }

    // MARK: - History

    func addToHistory(_ t: Track) {
        history.removeAll { $0.id == t.id }
        history.insert(t, at: 0)
        if history.count > 300 { history.removeLast(history.count - 300) }
        scheduleSave()
    }

    func clearHistory() {
        history.removeAll()
        scheduleSave()
    }

    // MARK: - Playlists

    @discardableResult
    func createPlaylist(title: String, tracks: [Track] = [], source: MusicSource? = nil) -> UserPlaylist {
        let p = UserPlaylist(title: title.isEmpty ? "Новый плейлист" : title, tracks: tracks, source: source)
        playlists.insert(p, at: 0)
        scheduleSave()
        return p
    }

    func add(_ t: Track, to playlistId: UUID) {
        guard let i = playlists.firstIndex(where: { $0.id == playlistId }) else { return }
        if !playlists[i].tracks.contains(where: { $0.id == t.id }) {
            playlists[i].tracks.append(t)
            PlayerEngine.shared.toast = "Добавлено в «\(playlists[i].title)»"
            scheduleSave()
        }
    }

    func updatePlaylist(_ p: UserPlaylist) {
        guard let i = playlists.firstIndex(where: { $0.id == p.id }) else { return }
        playlists[i] = p
        scheduleSave()
    }

    func deletePlaylist(_ id: UUID) {
        playlists.removeAll { $0.id == id }
        scheduleSave()
    }

    // MARK: - Persistence

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let s = try? JSONDecoder().decode(Snapshot.self, from: data) else { return }
        liked = s.liked
        downloads = s.downloads.filter { Storage.existingFile(for: $0, in: Storage.downloadsDir) != nil }
        history = s.history
        playlists = s.playlists
        dislikedKeys = Set(s.disliked)
        likedIds = Set(liked.map(\.id))
        downloadIds = Set(downloads.map(\.id))
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 600_000_000)
            guard let self, !Task.isCancelled else { return }
            let s = Snapshot(liked: self.liked, downloads: self.downloads, history: self.history,
                             playlists: self.playlists, disliked: Array(self.dislikedKeys))
            if let data = try? JSONEncoder().encode(s) {
                try? data.write(to: self.fileURL, options: .atomic)
            }
        }
    }
}
