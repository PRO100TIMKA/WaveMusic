import SwiftUI

struct TrackRow: View {
    let track: Track
    var rank: Int? = nil
    var showGenre: Bool = false
    let onTap: () -> Void

    @ObservedObject private var player = PlayerEngine.shared
    @ObservedObject private var library = LibraryStore.shared
    @State private var showPlaylistPicker = false

    private var isCurrent: Bool { player.current?.id == track.id }
    private var isLiked: Bool { library.isLiked(track) }
    private var isDownloaded: Bool { library.isDownloaded(track) }
    private var isDownloading: Bool { library.downloading.contains(track.id) }

    var body: some View {
        HStack(spacing: 12) {
            if let rank {
                Text("\(rank)")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(rank <= 3 ? YM.yellow : YM.textSecondary)
                    .frame(width: 24, alignment: .center)
            }

            Button(action: onTap) {
                HStack(spacing: 12) {
                    ZStack {
                        ArtworkView(url: track.artworkURL, radius: 10, symbolSize: 18)
                            .frame(width: 50, height: 50)
                        if isCurrent {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color.black.opacity(0.55))
                                .frame(width: 50, height: 50)
                            if player.isLoading {
                                ProgressView().tint(YM.yellow)
                            } else {
                                PlayingBarsView(isPlaying: player.isPlaying)
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(track.title)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(isCurrent ? YM.yellow : YM.textPrimary)
                            .lineLimit(1)

                        HStack(spacing: 6) {
                            SourceBadge(source: track.source)

                            if isDownloading {
                                ProgressView()
                                    .scaleEffect(0.55)
                                    .frame(width: 12, height: 12)
                            } else if isDownloaded {
                                Image(systemName: "arrow.down.circle.fill")
                                    .font(.system(size: 11))
                                    .foregroundStyle(YM.yellow)
                            }

                            Text(track.artist)
                                .font(.system(size: 13))
                                .foregroundStyle(YM.textSecondary)
                                .lineLimit(1)

                            if showGenre {
                                let g = GenreCatalog.canonical(track.genre)
                                if g != GenreCatalog.other {
                                    Text("· \(g)")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(YM.yellow.opacity(0.85))
                                        .lineLimit(1)
                                }
                            }
                        }
                    }
                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                library.toggleLike(track)
            } label: {
                Image(systemName: isLiked ? "heart.fill" : "heart")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(isLiked ? YM.red : YM.textMuted)
                    .frame(width: 34, height: 36)
            }
            .buttonStyle(.plain)

            Menu {
                menuItems
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(YM.textMuted)
                    .frame(width: 30, height: 36)
                    .contentShape(Rectangle())
            }
        }
        .padding(.vertical, 5)
        .contextMenu { menuItems }
        .sheet(isPresented: $showPlaylistPicker) {
            AddToPlaylistSheet(track: track)
                .presentationDetents([.medium, .large])
        }
    }

    @ViewBuilder
    private var menuItems: some View {
        Button {
            library.toggleLike(track)
        } label: {
            Label(isLiked ? "Убрать из «Мне нравится»" : "Мне нравится",
                  systemImage: isLiked ? "heart.slash" : "heart")
        }

        Button {
            WaveController.shared.start(seed: track)
        } label: {
            Label("Моя волна по треку", systemImage: "waveform")
        }

        Button {
            player.playNext(track)
        } label: {
            Label("Включить следующим", systemImage: "text.insert")
        }

        Button {
            player.addToQueue(track)
        } label: {
            Label("Добавить в очередь", systemImage: "text.append")
        }

        Button {
            showPlaylistPicker = true
        } label: {
            Label("Добавить в плейлист…", systemImage: "music.note.list")
        }

        if isDownloaded {
            Button(role: .destructive) {
                library.removeDownload(track)
            } label: {
                Label("Удалить загрузку", systemImage: "trash")
            }
        } else {
            Button {
                library.download(track)
            } label: {
                Label("Скачать офлайн", systemImage: "arrow.down.circle")
            }
        }

        if let url = track.shareURL {
            ShareLink(item: url) {
                Label("Поделиться ссылкой", systemImage: "square.and.arrow.up")
            }
        }
    }
}

struct AddToPlaylistSheet: View {
    let track: Track
    @ObservedObject private var library = LibraryStore.shared
    @Environment(\.dismiss) private var dismiss
    @State private var newTitle = ""

    var body: some View {
        NavigationStack {
            List {
                Section("Новый плейлист") {
                    HStack {
                        TextField("Название плейлиста", text: $newTitle)
                        Button("Создать") {
                            let p = library.createPlaylist(title: newTitle, tracks: [track])
                            PlayerEngine.shared.toast = "Создан «\(p.title)»"
                            dismiss()
                        }
                        .fontWeight(.semibold)
                        .foregroundStyle(YM.yellow)
                        .disabled(newTitle.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }

                if !library.playlists.isEmpty {
                    Section("Мои плейлисты") {
                        ForEach(library.playlists) { pl in
                            Button {
                                library.add(track, to: pl.id)
                                dismiss()
                            } label: {
                                HStack {
                                    Image(systemName: "music.note.list")
                                        .foregroundStyle(YM.yellow)
                                    Text(pl.title)
                                        .foregroundStyle(YM.textPrimary)
                                    Spacer()
                                    Text("\(pl.tracks.count)")
                                        .foregroundStyle(YM.textMuted)
                                }
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(YM.bg)
            .navigationTitle("В плейлист")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Закрыть") { dismiss() }
                        .foregroundStyle(YM.textSecondary)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
