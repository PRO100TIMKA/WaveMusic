import SwiftUI
import UIKit

struct FullPlayerView: View {
    @ObservedObject private var player = PlayerEngine.shared
    @ObservedObject private var library = LibraryStore.shared
    @ObservedObject private var eq = PlayerEngine.shared.equalizer
    @Environment(\.dismiss) private var dismiss

    @State private var ambientColor: Color = Color(hex: 0x2B2240)
    @State private var showEQ = false
    @State private var showQueue = false
    @State private var showPlaylistPicker = false

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [ambientColor.opacity(0.72), YM.bg, YM.bg],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
            .animation(.easeInOut(duration: 0.45), value: player.current?.id)

            if let track = player.current {
                VStack(spacing: 0) {
                    // Верхняя панель
                    HStack {
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "chevron.down")
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 40, height: 40)
                                .background(Color.white.opacity(0.1), in: Circle())
                        }

                        Spacer()

                        VStack(spacing: 2) {
                            Text(player.waveMode ? "МОЯ ВОЛНА" : "СЕЙЧАС ИГРАЕТ")
                                .font(.system(size: 11, weight: .heavy, design: .rounded))
                                .tracking(1.1)
                                .foregroundStyle(player.waveMode ? YM.yellow : YM.textSecondary)
                            Text(track.source.title)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.white.opacity(0.85))
                        }

                        Spacer()

                        Menu {
                            Button {
                                showPlaylistPicker = true
                            } label: {
                                Label("Добавить в плейлист…", systemImage: "music.note.list")
                            }
                            Button {
                                WaveController.shared.start(seed: track)
                            } label: {
                                Label("Моя волна по треку", systemImage: "waveform")
                            }
                            if let url = track.shareURL {
                                ShareLink(item: url) {
                                    Label("Поделиться ссылкой", systemImage: "square.and.arrow.up")
                                }
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 40, height: 40)
                                .background(Color.white.opacity(0.1), in: Circle())
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 10)

                    Spacer(minLength: 16)

                    // Обложка с плавным зумом как в Яндекс Музыке
                    ArtworkView(url: track.artworkURL, radius: 22, symbolSize: 48)
                        .aspectRatio(1, contentMode: .fit)
                        .frame(maxWidth: 330)
                        .scaleEffect(player.isPlaying ? 1.0 : 0.91)
                        .shadow(color: ambientColor.opacity(0.55), radius: 28, y: 14)
                        .animation(.spring(response: 0.42, dampingFraction: 0.75), value: player.isPlaying)
                        .padding(.horizontal, 28)

                    Spacer(minLength: 20)

                    // Название, артист, дизлайк / лайк
                    HStack(alignment: .center, spacing: 12) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(track.title)
                                .font(.system(size: 22, weight: .heavy))
                                .foregroundStyle(.white)
                                .lineLimit(1)

                            HStack(spacing: 7) {
                                SourceBadge(source: track.source)
                                if library.isDownloaded(track) {
                                    Label("Офлайн", systemImage: "checkmark.circle.fill")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(YM.yellow)
                                }
                                Text(track.artist)
                                    .font(.system(size: 16, weight: .medium))
                                    .foregroundStyle(YM.textSecondary)
                                    .lineLimit(1)
                            }
                        }

                        Spacer()

                        Button {
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            player.dislikeCurrent()
                        } label: {
                            Image(systemName: "heart.slash")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(YM.textSecondary)
                                .frame(width: 40, height: 40)
                        }
                        .accessibilityLabel("Не нравится")

                        Button {
                            library.toggleLike(track)
                        } label: {
                            Image(systemName: library.isLiked(track) ? "heart.fill" : "heart")
                                .font(.system(size: 23, weight: .bold))
                                .foregroundStyle(library.isLiked(track) ? YM.red : .white)
                                .frame(width: 42, height: 42)
                        }
                        .accessibilityLabel("Мне нравится")
                    }
                    .padding(.horizontal, 24)

                    // Полоса перемотки
                    PlayerScrubber(duration: player.duration) { sec in
                        player.seek(to: sec)
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 18)

                    // Кнопки управления воспроизведением
                    HStack {
                        Button {
                            player.toggleShuffle()
                        } label: {
                            Image(systemName: "shuffle")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(player.shuffled ? YM.yellow : YM.textSecondary)
                                .frame(width: 44, height: 44)
                        }

                        Spacer()

                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            player.previous()
                        } label: {
                            Image(systemName: "backward.end.fill")
                                .font(.system(size: 26, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 52, height: 52)
                        }

                        Spacer()

                        Button {
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            player.togglePlay()
                        } label: {
                            ZStack {
                                Circle()
                                    .fill(YM.yellow)
                                    .frame(width: 72, height: 72)
                                    .shadow(color: YM.yellow.opacity(0.35), radius: 16, y: 6)

                                if player.isLoading {
                                    ProgressView()
                                        .tint(.black)
                                        .scaleEffect(1.2)
                                } else {
                                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                                        .font(.system(size: 28, weight: .black))
                                        .foregroundStyle(.black)
                                        .offset(x: player.isPlaying ? 0 : 2)
                                }
                            }
                        }

                        Spacer()

                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            player.next()
                        } label: {
                            Image(systemName: "forward.end.fill")
                                .font(.system(size: 26, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 52, height: 52)
                        }

                        Spacer()

                        Button {
                            player.cycleRepeat()
                        } label: {
                            Image(systemName: player.repeatMode == .one ? "repeat.1" : "repeat")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(player.repeatMode == .off ? YM.textSecondary : YM.yellow)
                                .frame(width: 44, height: 44)
                        }
                    }
                    .padding(.horizontal, 22)
                    .padding(.top, 14)

                    Spacer(minLength: 16)

                    // Нижняя панель: Аудиовыход (динамики / Bluetooth), Эквалайзер, Скачать, Очередь
                    HStack(spacing: 12) {
                        AudioRouteButton(compact: false)

                        Spacer()

                        // Эквалайзер
                        Button {
                            showEQ = true
                        } label: {
                            ZStack(alignment: .topTrailing) {
                                Image(systemName: "slider.vertical.3")
                                    .font(.system(size: 18, weight: .semibold))
                                    .foregroundStyle(eq.enabled ? YM.yellow : YM.textSecondary)
                                    .frame(width: 42, height: 42)
                                    .background(YM.surfaceElevated, in: Circle())
                                if eq.enabled {
                                    Circle()
                                        .fill(YM.yellow)
                                        .frame(width: 8, height: 8)
                                        .offset(x: -2, y: 2)
                                }
                            }
                        }
                        .accessibilityLabel("Эквалайзер")

                        // Скачивание офлайн
                        Button {
                            if library.isDownloaded(track) {
                                library.removeDownload(track)
                            } else {
                                library.download(track)
                            }
                        } label: {
                            ZStack {
                                if library.downloading.contains(track.id) {
                                    ProgressView().tint(YM.yellow)
                                } else {
                                    Image(systemName: library.isDownloaded(track) ? "arrow.down.circle.fill" : "arrow.down.to.line")
                                        .font(.system(size: 18, weight: .semibold))
                                        .foregroundStyle(library.isDownloaded(track) ? YM.yellow : YM.textSecondary)
                                }
                            }
                            .frame(width: 42, height: 42)
                            .background(YM.surfaceElevated, in: Circle())
                        }
                        .accessibilityLabel("Скачать трек")

                        // Очередь
                        Button {
                            showQueue = true
                        } label: {
                            Image(systemName: "list.bullet")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(YM.textSecondary)
                                .frame(width: 42, height: 42)
                                .background(YM.surfaceElevated, in: Circle())
                        }
                        .accessibilityLabel("Очередь воспроизведения")
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 22)
                }
                .task(id: track.artworkURL) {
                    ambientColor = await ImagePipeline.shared.dominantColor(for: track.artworkURL)
                }
                .sheet(isPresented: $showPlaylistPicker) {
                    AddToPlaylistSheet(track: track)
                        .presentationDetents([.medium, .large])
                }
            }
        }
        .sheet(isPresented: $showEQ) {
            EqualizerView()
        }
        .sheet(isPresented: $showQueue) {
            QueueSheet()
        }
        .preferredColorScheme(.dark)
    }
}

private struct PlayerScrubber: View {
    @ObservedObject private var clock = PlayerEngine.shared.clock
    let duration: TimeInterval
    let onSeek: (TimeInterval) -> Void

    @State private var isDragging = false
    @State private var dragTime: TimeInterval = 0

    private var displayedTime: TimeInterval {
        isDragging ? dragTime : clock.time
    }

    var body: some View {
        VStack(spacing: 7) {
            GeometryReader { geo in
                let w = max(geo.size.width, 1)
                let progress = duration > 0 ? min(max(displayedTime / duration, 0), 1) : 0
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.16))
                        .frame(height: isDragging ? 7 : 4)
                    Capsule()
                        .fill(YM.yellow)
                        .frame(width: w * progress, height: isDragging ? 7 : 4)
                    Circle()
                        .fill(YM.yellow)
                        .frame(width: isDragging ? 16 : 11, height: isDragging ? 16 : 11)
                        .offset(x: max(0, min(w * progress - (isDragging ? 8 : 5.5), w - 11)))
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { v in
                            guard duration > 0 else { return }
                            isDragging = true
                            let frac = min(max(0, v.location.x / w), 1)
                            dragTime = frac * duration
                        }
                        .onEnded { v in
                            guard duration > 0 else { isDragging = false; return }
                            let frac = min(max(0, v.location.x / w), 1)
                            let target = frac * duration
                            onSeek(target)
                            isDragging = false
                        }
                )
            }
            .frame(height: 22)

            HStack {
                Text(displayedTime.mmss)
                Spacer()
                Text(duration.mmss)
            }
            .font(.system(size: 12, weight: .medium, design: .monospaced))
            .foregroundStyle(YM.textSecondary)
        }
    }
}

struct QueueSheet: View {
    @ObservedObject private var player = PlayerEngine.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if let current = player.current {
                    Section("Сейчас играет") {
                        HStack(spacing: 12) {
                            ArtworkView(url: current.artworkURL, radius: 8)
                                .frame(width: 44, height: 44)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(current.title)
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundStyle(YM.yellow)
                                    .lineLimit(1)
                                Text(current.artist)
                                    .font(.system(size: 13))
                                    .foregroundStyle(YM.textSecondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            PlayingBarsView(isPlaying: player.isPlaying)
                        }
                        .listRowBackground(YM.surface)
                    }
                }

                Section(player.waveMode ? "Далее в Моей волне" : "Далее в очереди (\(player.upNext.count))") {
                    ForEach(Array(player.upNext.enumerated()), id: \.offset) { offset, t in
                        let queueIndex = player.index + 1 + offset
                        Button {
                            player.jump(to: queueIndex)
                        } label: {
                            HStack(spacing: 12) {
                                ArtworkView(url: t.artworkURL, radius: 8)
                                    .frame(width: 42, height: 42)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(t.title)
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(YM.textPrimary)
                                        .lineLimit(1)
                                    HStack(spacing: 5) {
                                        SourceBadge(source: t.source)
                                        Text(t.artist)
                                            .font(.system(size: 12))
                                            .foregroundStyle(YM.textSecondary)
                                            .lineLimit(1)
                                    }
                                }
                                Spacer()
                                Text(t.duration.mmss)
                                    .font(.system(size: 12, design: .monospaced))
                                    .foregroundStyle(YM.textMuted)
                            }
                        }
                        .listRowBackground(YM.surface)
                    }
                    .onDelete { offsets in
                        let mapped = IndexSet(offsets.map { player.index + 1 + $0 })
                        player.removeFromQueue(at: mapped)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(YM.bg)
            .navigationTitle("Очередь")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Готово") { dismiss() }
                        .fontWeight(.semibold)
                        .foregroundStyle(YM.yellow)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
