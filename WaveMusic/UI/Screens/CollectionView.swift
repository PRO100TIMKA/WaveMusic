import SwiftUI
import UniformTypeIdentifiers

struct CollectionView: View {
    @ObservedObject private var library = LibraryStore.shared
    @ObservedObject private var player = PlayerEngine.shared

    @State private var showImporter = false
    @State private var showFileImporter = false
    @State private var showNewPlaylistAlert = false
    @State private var newPlaylistTitle = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // Главная карточка «Мне нравится»
                    NavigationLink {
                        LikedTracksView()
                    } label: {
                        HStack(spacing: 16) {
                            ZStack {
                                LinearGradient(
                                    colors: [Color(hex: 0xFF335F), Color(hex: 0x9B1B5A)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                                Image(systemName: "heart.fill")
                                    .font(.system(size: 26, weight: .bold))
                                    .foregroundStyle(.white)
                            }
                            .frame(width: 62, height: 62)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                            VStack(alignment: .leading, spacing: 4) {
                                Text("Мне нравится")
                                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                                    .foregroundStyle(.white)
                                Text("\(library.liked.count) треков · сортировка по жанрам")
                                    .font(.system(size: 13))
                                    .foregroundStyle(YM.textSecondary)
                            }

                            Spacer()

                            if !library.liked.isEmpty {
                                Button {
                                    player.play(library.liked.map(\.track))
                                } label: {
                                    Image(systemName: "play.fill")
                                        .font(.system(size: 16, weight: .black))
                                        .foregroundStyle(.black)
                                        .frame(width: 40, height: 40)
                                        .background(YM.yellow, in: Circle())
                                }
                                .buttonStyle(.plain)
                            } else {
                                Image(systemName: "chevron.right")
                                    .foregroundStyle(YM.textMuted)
                            }
                        }
                        .padding(14)
                        .background(YM.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .strokeBorder(YM.stroke, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)

                    // Скачанные и История
                    HStack(spacing: 12) {
                        NavigationLink {
                            DownloadsScreen()
                        } label: {
                            CollectionNavCard(
                                icon: "arrow.down.circle.fill",
                                accent: YM.yellow,
                                title: "Скачанные",
                                subtitle: library.downloading.isEmpty
                                    ? "\(library.downloads.count) треков офлайн"
                                    : "Загрузка: \(library.downloading.count)…"
                            )
                        }
                        .buttonStyle(.plain)

                        NavigationLink {
                            HistoryScreen()
                        } label: {
                            CollectionNavCard(
                                icon: "clock.arrow.circlepath",
                                accent: Color(hex: 0x38BDF8),
                                title: "История",
                                subtitle: "\(library.history.count) прослушано"
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    // Импорт библиотек и локальных файлов
                    VStack(spacing: 10) {
                        Button {
                            showImporter = true
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "square.and.arrow.down.on.square.fill")
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundStyle(.black)
                                    .frame(width: 40, height: 40)
                                    .background(YM.yellow, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Перенести плейлист с площадки")
                                        .font(.system(size: 15, weight: .bold))
                                        .foregroundStyle(.white)
                                    Text("Яндекс Музыка, SoundCloud, YouTube, Deezer, Spotify")
                                        .font(.system(size: 12))
                                        .foregroundStyle(YM.textSecondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(YM.textMuted)
                            }
                            .padding(14)
                            .background(YM.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        }
                        .buttonStyle(.plain)

                        Button {
                            showFileImporter = true
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "folder.fill.badge.plus")
                                    .font(.system(size: 17, weight: .bold))
                                    .foregroundStyle(YM.yellow)
                                    .frame(width: 40, height: 40)
                                    .background(YM.surfaceElevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Импорт аудио из «Файлов»")
                                        .font(.system(size: 15, weight: .bold))
                                        .foregroundStyle(.white)
                                    Text("MP3, M4A, FLAC, WAV, AAC из Telegram или iCloud")
                                        .font(.system(size: 12))
                                        .foregroundStyle(YM.textSecondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                Image(systemName: "plus")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(YM.textMuted)
                            }
                            .padding(14)
                            .background(YM.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }

                    // Плейлисты пользователя и импортированные библиотеки
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text("Плейлисты")
                                .font(.system(size: 20, weight: .heavy, design: .rounded))
                                .foregroundStyle(.white)
                            Spacer()
                            Button {
                                newPlaylistTitle = ""
                                showNewPlaylistAlert = true
                            } label: {
                                Label("Создать", systemImage: "plus")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(YM.yellow)
                            }
                        }

                        if library.playlists.isEmpty {
                            ContentUnavailablePlaceholder(
                                icon: "music.note.list",
                                title: "Нет плейлистов",
                                subtitle: "Создайте свой плейлист или перенесите готовый по ссылке с Яндекс Музыки, SoundCloud, YouTube, Deezer или Spotify."
                            )
                        } else {
                            VStack(spacing: 10) {
                                ForEach(library.playlists) { pl in
                                    NavigationLink(value: pl.id) {
                                        PlaylistRowCard(playlist: pl)
                                    }
                                    .buttonStyle(.plain)
                                    .contextMenu {
                                        Button {
                                            player.play(pl.tracks)
                                        } label: {
                                            Label("Слушать", systemImage: "play.fill")
                                        }
                                        Button {
                                            library.downloadAll(pl.tracks)
                                        } label: {
                                            Label("Скачать весь плейлист", systemImage: "arrow.down.circle")
                                        }
                                        Button(role: .destructive) {
                                            library.deletePlaylist(pl.id)
                                        } label: {
                                            Label("Удалить плейлист", systemImage: "trash")
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 130)
            }
            .background(YM.bg.ignoresSafeArea())
            .navigationTitle("Коллекция")
            .navigationBarTitleDisplayMode(.large)
            .navigationDestination(for: UUID.self) { id in
                UserPlaylistDetailView(playlistId: id)
            }
            .sheet(isPresented: $showImporter) {
                ImportPlaylistSheet()
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [.audio],
                allowsMultipleSelection: true
            ) { result in
                if case .success(let urls) = result {
                    library.importLocalFiles(urls)
                }
            }
            .alert("Новый плейлист", isPresented: $showNewPlaylistAlert) {
                TextField("Название", text: $newPlaylistTitle)
                Button("Отмена", role: .cancel) {}
                Button("Создать") {
                    library.createPlaylist(title: newPlaylistTitle)
                }
            }
        }
    }
}

private struct CollectionNavCard: View {
    let icon: String
    let accent: Color
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(accent)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.white)
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(YM.textSecondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(YM.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(YM.stroke, lineWidth: 1)
        )
    }
}

private struct PlaylistRowCard: View {
    let playlist: UserPlaylist

    var body: some View {
        HStack(spacing: 14) {
            ArtworkView(url: playlist.tracks.first?.artworkURL, radius: 12, symbolSize: 20)
                .frame(width: 56, height: 56)

            VStack(alignment: .leading, spacing: 4) {
                Text(playlist.title)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    if let src = playlist.source {
                        SourceBadge(source: src)
                    }
                    Text("\(playlist.tracks.count) треков")
                        .font(.system(size: 13))
                        .foregroundStyle(YM.textSecondary)
                }
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(YM.textMuted)
        }
        .padding(12)
        .background(YM.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct DownloadsScreen: View {
    @ObservedObject private var library = LibraryStore.shared
    @ObservedObject private var player = PlayerEngine.shared
    @State private var showFileImporter = false
    @State private var selectedGenre: String? = nil

    private var genres: [String] {
        let all = Set(library.downloads.map { GenreCatalog.canonical($0.genre) })
        return all.sorted()
    }

    private var filtered: [Track] {
        guard let selectedGenre else { return library.downloads }
        return library.downloads.filter { GenreCatalog.canonical($0.genre) == selectedGenre }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if library.downloads.isEmpty {
                    ContentUnavailablePlaceholder(
                        icon: "arrow.down.circle",
                        title: "Нет скачанных треков",
                        subtitle: "Нажмите «Скачать офлайн» в меню любого трека или добавьте свои аудиофайлы из приложения «Файлы»."
                    )
                    .padding(.top, 36)
                } else {
                    PlaylistActionHeader(
                        tracks: filtered,
                        onPlay: { player.play(filtered) },
                        onShuffle: { player.playShuffled(filtered) },
                        onDownloadAll: nil
                    )

                    if genres.count > 1 {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                FilterChip(title: "Все (\(library.downloads.count))", active: selectedGenre == nil) {
                                    selectedGenre = nil
                                }
                                ForEach(genres, id: \.self) { g in
                                    FilterChip(title: g, active: selectedGenre == g) {
                                        selectedGenre = (selectedGenre == g) ? nil : g
                                    }
                                }
                            }
                        }
                    }

                    LazyVStack(spacing: 2) {
                        ForEach(Array(filtered.enumerated()), id: \.element.id) { idx, t in
                            TrackRow(track: t, showGenre: true) {
                                player.play(filtered, startAt: idx)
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
        .navigationTitle("Скачанные")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    showFileImporter = true
                } label: {
                    Image(systemName: "folder.badge.plus")
                        .foregroundStyle(YM.yellow)
                }
            }
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.audio],
            allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result {
                library.importLocalFiles(urls)
            }
        }
    }
}

struct HistoryScreen: View {
    @ObservedObject private var library = LibraryStore.shared
    @ObservedObject private var player = PlayerEngine.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if library.history.isEmpty {
                    ContentUnavailablePlaceholder(
                        icon: "clock",
                        title: "История пуста",
                        subtitle: "Здесь появятся все прослушанные треки"
                    )
                    .padding(.top, 40)
                } else {
                    LazyVStack(spacing: 2) {
                        ForEach(Array(library.history.enumerated()), id: \.element.id) { idx, t in
                            TrackRow(track: t) {
                                player.play(library.history, startAt: idx)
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
        .navigationTitle("История")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !library.history.isEmpty {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Очистить") {
                        library.clearHistory()
                    }
                    .foregroundStyle(YM.textSecondary)
                }
            }
        }
    }
}

struct UserPlaylistDetailView: View {
    let playlistId: UUID
    @ObservedObject private var library = LibraryStore.shared
    @ObservedObject private var player = PlayerEngine.shared
    @Environment(\.dismiss) private var dismiss

    private var playlist: UserPlaylist? {
        library.playlists.first { $0.id == playlistId }
    }

    var body: some View {
        Group {
            if let pl = playlist {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack(spacing: 16) {
                            ArtworkView(url: pl.tracks.first?.artworkURL, radius: 16, symbolSize: 28)
                                .frame(width: 86, height: 86)
                            VStack(alignment: .leading, spacing: 5) {
                                if let src = pl.source {
                                    SourceBadge(source: src)
                                }
                                Text(pl.title)
                                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                                    .foregroundStyle(.white)
                                    .lineLimit(2)
                                Text("\(pl.tracks.count) треков")
                                    .font(.system(size: 13))
                                    .foregroundStyle(YM.textSecondary)
                            }
                            Spacer()
                        }

                        if pl.tracks.isEmpty {
                            ContentUnavailablePlaceholder(
                                icon: "music.note",
                                title: "В плейлисте пока нет треков",
                                subtitle: "Добавляйте треки через меню «⋯» рядом с любой песней"
                            )
                        } else {
                            PlaylistActionHeader(
                                tracks: pl.tracks,
                                onPlay: { player.play(pl.tracks) },
                                onShuffle: { player.playShuffled(pl.tracks) },
                                onDownloadAll: { library.downloadAll(pl.tracks) }
                            )

                            LazyVStack(spacing: 2) {
                                ForEach(Array(pl.tracks.enumerated()), id: \.element.id) { idx, t in
                                    TrackRow(track: t, showGenre: true) {
                                        player.play(pl.tracks, startAt: idx)
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
                    .padding(.bottom, 120)
                }
                .navigationTitle(pl.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Menu {
                            Button {
                                library.downloadAll(pl.tracks)
                            } label: {
                                Label("Скачать все треки", systemImage: "arrow.down.circle")
                            }
                            Button(role: .destructive) {
                                library.deletePlaylist(pl.id)
                                dismiss()
                            } label: {
                                Label("Удалить плейлист", systemImage: "trash")
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                                .foregroundStyle(YM.yellow)
                        }
                    }
                }
            } else {
                Color.clear
            }
        }
        .background(YM.bg.ignoresSafeArea())
    }
}
