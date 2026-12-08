import SwiftUI

enum LikedSortMode: String, CaseIterable, Identifiable {
    case date = "По дате"
    case genre = "По жанрам"
    case artist = "По артисту"
    case title = "По названию"
    var id: String { rawValue }
}

/// Экран «Мне нравится» с сортировкой по дате, жанрам, исполнителям и фильтром по жанрам.
struct LikedTracksView: View {
    @ObservedObject private var library = LibraryStore.shared
    @ObservedObject private var player = PlayerEngine.shared

    @State private var sortMode: LikedSortMode = .date
    @State private var selectedGenre: String? = nil
    @State private var query = ""

    private var genreCounts: [(name: String, count: Int)] {
        var counts: [String: Int] = [:]
        for item in library.liked {
            let g = GenreCatalog.canonical(item.track.genre)
            counts[g, default: 0] += 1
        }
        return counts
            .map { (name: $0.key, count: $0.value) }
            .sorted { a, b in
                if a.name == GenreCatalog.other { return false }
                if b.name == GenreCatalog.other { return true }
                return a.count != b.count ? a.count > b.count : a.name < b.name
            }
    }

    private var filteredLiked: [LikedTrack] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return library.liked.filter { item in
            if let selectedGenre, GenreCatalog.canonical(item.track.genre) != selectedGenre {
                return false
            }
            if !q.isEmpty {
                let hay = "\(item.track.title) \(item.track.artist) \(item.track.genre ?? "")".lowercased()
                return hay.contains(q)
            }
            return true
        }
    }

    private var sortedTracks: [Track] {
        switch sortMode {
        case .date:
            return filteredLiked.sorted { $0.date > $1.date }.map(\.track)
        case .genre:
            return filteredLiked.sorted { a, b in
                let ga = GenreCatalog.canonical(a.track.genre)
                let gb = GenreCatalog.canonical(b.track.genre)
                if ga != gb {
                    if ga == GenreCatalog.other { return false }
                    if gb == GenreCatalog.other { return true }
                    return ga < gb
                }
                return a.date > b.date
            }.map(\.track)
        case .artist:
            return filteredLiked.sorted {
                $0.track.artist.localizedCaseInsensitiveCompare($1.track.artist) == .orderedAscending
            }.map(\.track)
        case .title:
            return filteredLiked.sorted {
                $0.track.title.localizedCaseInsensitiveCompare($1.track.title) == .orderedAscending
            }.map(\.track)
        }
    }

    private var groupedByGenre: [(genre: String, tracks: [(index: Int, track: Track)])] {
        let list = sortedTracks
        var order: [String] = []
        var dict: [String: [(Int, Track)]] = [:]
        for (idx, t) in list.enumerated() {
            let g = GenreCatalog.canonical(t.genre)
            if dict[g] == nil { order.append(g) }
            dict[g, default: []].append((idx, t))
        }
        return order.map { ($0, dict[$0] ?? []) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // Шапка «Мне нравится» в стиле Яндекс Музыки
                ZStack(alignment: .bottomLeading) {
                    LinearGradient(
                        colors: [Color(hex: 0xFF2E5B), Color(hex: 0x6E1B48), YM.surface],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .frame(height: 148)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))

                    HStack(spacing: 16) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(Color.white.opacity(0.18))
                                .frame(width: 64, height: 64)
                            Image(systemName: "heart.fill")
                                .font(.system(size: 30, weight: .bold))
                                .foregroundStyle(.white)
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text("Мне нравится")
                                .font(.system(size: 24, weight: .heavy, design: .rounded))
                                .foregroundStyle(.white)
                            Text("\(library.liked.count) треков · со всех площадок")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(.white.opacity(0.82))
                        }
                    }
                    .padding(18)
                }

                if library.liked.isEmpty {
                    ContentUnavailablePlaceholder(
                        icon: "heart",
                        title: "Пока нет любимых треков",
                        subtitle: "Нажимайте сердечко на треках в Моей волне, чартах или поиске — они соберутся здесь с сортировкой по жанрам."
                    )
                    .padding(.top, 24)
                } else {
                    PlaylistActionHeader(
                        tracks: sortedTracks,
                        onPlay: { player.play(sortedTracks) },
                        onShuffle: { player.playShuffled(sortedTracks) },
                        onDownloadAll: { library.downloadAll(sortedTracks) }
                    )

                    // Поиск и выбор сортировки
                    HStack(spacing: 10) {
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass")
                                .foregroundStyle(YM.textMuted)
                            TextField("Поиск в любимых", text: $query)
                                .font(.system(size: 14))
                                .foregroundStyle(.white)
                            if !query.isEmpty {
                                Button { query = "" } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(YM.textMuted)
                                }
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(YM.surfaceElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                        Menu {
                            ForEach(LikedSortMode.allCases) { mode in
                                Button {
                                    sortMode = mode
                                } label: {
                                    HStack {
                                        Text(mode.rawValue)
                                        if sortMode == mode { Image(systemName: "checkmark") }
                                    }
                                }
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "arrow.up.arrow.down")
                                    .font(.system(size: 12, weight: .bold))
                                Text(sortMode.rawValue)
                                    .font(.system(size: 12, weight: .semibold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(YM.yellow)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(YM.surfaceElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                    }

                    // Фильтр по жанрам
                    if !genreCounts.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                FilterChip(
                                    title: "Все (\(library.liked.count))",
                                    active: selectedGenre == nil
                                ) {
                                    selectedGenre = nil
                                }
                                ForEach(genreCounts, id: \.name) { item in
                                    FilterChip(
                                        title: "\(item.name) (\(item.count))",
                                        active: selectedGenre == item.name
                                    ) {
                                        selectedGenre = (selectedGenre == item.name) ? nil : item.name
                                    }
                                }
                            }
                        }
                    }

                    // Список (при сортировке «По жанрам» группируем по секциям жанров)
                    if sortedTracks.isEmpty {
                        ContentUnavailablePlaceholder(
                            icon: "magnifyingglass",
                            title: "Ничего не найдено",
                            subtitle: "Попробуйте выбрать другой жанр или очистить поиск"
                        )
                    } else if sortMode == .genre {
                        LazyVStack(alignment: .leading, spacing: 16) {
                            ForEach(groupedByGenre, id: \.genre) { group in
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text(group.genre)
                                            .font(.system(size: 16, weight: .heavy, design: .rounded))
                                            .foregroundStyle(YM.yellow)
                                        Text("\(group.tracks.count)")
                                            .font(.system(size: 12, weight: .bold))
                                            .foregroundStyle(YM.textMuted)
                                        Spacer()
                                        Button("Слушать жанр") {
                                            player.play(group.tracks.map(\.track))
                                        }
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(YM.textSecondary)
                                    }
                                    .padding(.top, 4)

                                    ForEach(group.tracks, id: \.track.id) { pair in
                                        TrackRow(track: pair.track, showGenre: false) {
                                            player.play(sortedTracks, startAt: pair.index)
                                        }
                                    }
                                }
                            }
                        }
                    } else {
                        LazyVStack(spacing: 2) {
                            ForEach(Array(sortedTracks.enumerated()), id: \.element.id) { idx, t in
                                TrackRow(track: t, showGenre: true) {
                                    player.play(sortedTracks, startAt: idx)
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 120)
        }
        .background(YM.bg.ignoresSafeArea())
        .navigationTitle("Мне нравится")
        .navigationBarTitleDisplayMode(.inline)
    }
}
