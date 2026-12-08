import SwiftUI

struct GenreCard: View {
    let genre: Genre

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            LinearGradient(
                colors: genre.colors.map { Color(hex: $0) },
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Image(systemName: genre.symbol)
                .font(.system(size: 42, weight: .bold))
                .foregroundStyle(.white.opacity(0.18))
                .rotationEffect(.degrees(-14))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .padding(10)

            Text(genre.name)
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.35), radius: 4, y: 2)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .padding(12)
        }
        .frame(height: 86)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.7)
        )
    }
}

struct GenreDetailView: View {
    let genre: Genre
    @ObservedObject private var player = PlayerEngine.shared
    @ObservedObject private var library = LibraryStore.shared
    @State private var tracks: [Track] = []
    @State private var loading = true
    @State private var sourceFilter: MusicSource? = nil

    private var filteredTracks: [Track] {
        guard let sourceFilter else { return tracks }
        return tracks.filter { $0.source == sourceFilter }
    }

    private var availableSources: [MusicSource] {
        let set = Set(tracks.map(\.source))
        return MusicSource.allCases.filter { set.contains($0) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // Шапка жанра
                ZStack(alignment: .bottomLeading) {
                    LinearGradient(
                        colors: genre.colors.map { Color(hex: $0) } + [YM.bg],
                        startPoint: .topLeading,
                        endPoint: .bottom
                    )
                    .frame(height: 170)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))

                    HStack(spacing: 14) {
                        Image(systemName: genre.symbol)
                            .font(.system(size: 32, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 60, height: 60)
                            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                        VStack(alignment: .leading, spacing: 4) {
                            Text("ЖАНР")
                                .font(.system(size: 11, weight: .heavy))
                                .tracking(1.1)
                                .foregroundStyle(.white.opacity(0.75))
                            Text(genre.name)
                                .font(.system(size: 26, weight: .heavy, design: .rounded))
                                .foregroundStyle(.white)
                            if !tracks.isEmpty {
                                Text("\(tracks.count) треков")
                                    .font(.system(size: 13))
                                    .foregroundStyle(.white.opacity(0.8))
                            }
                        }
                    }
                    .padding(18)
                }

                if loading {
                    HStack {
                        Spacer()
                        ProgressView("Загружаем подборку…")
                            .tint(YM.yellow)
                            .foregroundStyle(YM.textSecondary)
                        Spacer()
                    }
                    .padding(.vertical, 50)
                } else if tracks.isEmpty {
                    ContentUnavailablePlaceholder(
                        icon: "wifi.exclamationmark",
                        title: "Не удалось загрузить жанр",
                        subtitle: "Проверьте подключение или обновите зеркала в настройках"
                    )
                } else {
                    PlaylistActionHeader(
                        tracks: filteredTracks,
                        onPlay: { player.play(filteredTracks) },
                        onShuffle: { player.playShuffled(filteredTracks) },
                        onDownloadAll: { library.downloadAll(filteredTracks) }
                    )

                    if availableSources.count > 1 {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                FilterChip(title: "Все площадки", active: sourceFilter == nil) {
                                    sourceFilter = nil
                                }
                                ForEach(availableSources) { src in
                                    FilterChip(title: src.title, active: sourceFilter == src) {
                                        sourceFilter = src
                                    }
                                }
                            }
                        }
                    }

                    LazyVStack(spacing: 2) {
                        ForEach(Array(filteredTracks.enumerated()), id: \.element.id) { i, t in
                            TrackRow(track: t, rank: i + 1) {
                                player.play(filteredTracks, startAt: i)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 120)
        }
        .background(YM.bg.ignoresSafeArea())
        .navigationTitle(genre.name)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard tracks.isEmpty else { return }
            loading = true
            tracks = await MusicAggregator.genreTracks(genre)
            loading = false
        }
    }
}

struct TrackListView: View {
    let title: String
    let tracks: [Track]
    var numbered: Bool = false

    @ObservedObject private var player = PlayerEngine.shared
    @ObservedObject private var library = LibraryStore.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if tracks.isEmpty {
                    ContentUnavailablePlaceholder(
                        icon: "music.note.list",
                        title: "Список пуст",
                        subtitle: "Добавьте треки или включите Мою волну"
                    )
                    .padding(.top, 40)
                } else {
                    PlaylistActionHeader(
                        tracks: tracks,
                        onPlay: { player.play(tracks) },
                        onShuffle: { player.playShuffled(tracks) },
                        onDownloadAll: { library.downloadAll(tracks) }
                    )

                    LazyVStack(spacing: 2) {
                        ForEach(Array(tracks.enumerated()), id: \.element.id) { idx, t in
                            TrackRow(track: t, rank: numbered ? idx + 1 : nil, showGenre: true) {
                                player.play(tracks, startAt: idx)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 120)
        }
        .background(YM.bg.ignoresSafeArea())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.large)
    }
}

struct PlaylistActionHeader: View {
    let tracks: [Track]
    let onPlay: () -> Void
    let onShuffle: () -> Void
    var onDownloadAll: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onPlay) {
                HStack(spacing: 8) {
                    Image(systemName: "play.fill")
                    Text("Слушать")
                        .fontWeight(.bold)
                }
                .font(.system(size: 15))
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(YM.yellow, in: Capsule())
            }
            .buttonStyle(.plain)

            Button(action: onShuffle) {
                HStack(spacing: 7) {
                    Image(systemName: "shuffle")
                    Text("Шаффл")
                        .fontWeight(.semibold)
                }
                .font(.system(size: 14))
                .foregroundStyle(.white)
                .padding(.horizontal, 18)
                .padding(.vertical, 13)
                .background(YM.surfaceElevated, in: Capsule())
            }
            .buttonStyle(.plain)

            if let onDownloadAll {
                Button(action: onDownloadAll) {
                    Image(systemName: "arrow.down.to.line")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(YM.yellow)
                        .frame(width: 44, height: 44)
                        .background(YM.surfaceElevated, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Скачать все треки")
            }
        }
    }
}

struct FilterChip: View {
    let title: String
    let active: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(active ? Color.black : YM.textPrimary)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(active ? YM.yellow : YM.surfaceElevated, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct ContentUnavailablePlaceholder: View {
    let icon: String
    let title: String
    let subtitle: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 38, weight: .semibold))
                .foregroundStyle(YM.textMuted)
            Text(title)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(YM.textPrimary)
            Text(subtitle)
                .font(.system(size: 13))
                .foregroundStyle(YM.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
    }
}
