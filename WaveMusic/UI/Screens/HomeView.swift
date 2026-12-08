import SwiftUI

struct HomeView: View {
    @ObservedObject private var player = PlayerEngine.shared
    @ObservedObject private var library = LibraryStore.shared
    @ObservedObject private var eq = PlayerEngine.shared.equalizer

    @State private var tiktokTracks: [Track] = []
    @State private var chartTracks: [Track] = []
    @State private var loading = true
    @State private var showEQ = false
    @State private var showImporter = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    // Верхняя шапка в духе Яндекс Музыки
                    HStack(spacing: 10) {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(YM.yellow)
                                .frame(width: 10, height: 10)
                            Text("Wave")
                                .font(.system(size: 24, weight: .black, design: .rounded))
                                .foregroundStyle(.white)
                        }

                        Spacer()

                        AudioRouteButton(compact: true)

                        Button {
                            showEQ = true
                        } label: {
                            Image(systemName: "slider.vertical.3")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(eq.enabled ? YM.yellow : .white)
                                .frame(width: 34, height: 34)
                                .background(YM.surfaceElevated, in: Circle())
                        }
                        .accessibilityLabel("Эквалайзер")

                        Button {
                            showImporter = true
                        } label: {
                            Image(systemName: "arrow.down.doc")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 34, height: 34)
                                .background(YM.surfaceElevated, in: Circle())
                        }
                        .accessibilityLabel("Импорт плейлиста")
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)

                    // Сфера «Моя волна»
                    WaveHeroCard()

                    // Быстрый доступ к «Мне нравится» и «Скачанным»
                    HStack(spacing: 12) {
                        NavigationLink {
                            LikedTracksView()
                        } label: {
                            QuickCollectionTile(
                                icon: "heart.fill",
                                iconColor: YM.red,
                                title: "Мне нравится",
                                subtitle: "\(library.liked.count) треков"
                            )
                        }
                        .buttonStyle(.plain)

                        NavigationLink {
                            DownloadsScreen()
                        } label: {
                            QuickCollectionTile(
                                icon: "arrow.down.circle.fill",
                                iconColor: YM.yellow,
                                title: "Скачанные",
                                subtitle: "\(library.downloads.count) офлайн"
                            )
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 16)

                    // Нашумевшие хиты из TikTok / SoundCloud / YouTube
                    if !tiktokTracks.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            SectionHeader(title: "В тренде TikTok", subtitle: "Вирусные треки, ремиксы и фонк") {
                                NavigationLink(value: TrackListRoute(title: "В тренде TikTok", tracks: tiktokTracks)) {
                                    Text("Все")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(YM.yellow)
                                }
                            }
                            .padding(.horizontal, 16)

                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(alignment: .top, spacing: 14) {
                                    ForEach(Array(Array(tiktokTracks.prefix(18)).chunked(3).enumerated()), id: \.offset) { colIdx, group in
                                        VStack(spacing: 4) {
                                            ForEach(Array(group.enumerated()), id: \.element.id) { rowIdx, t in
                                                let flatIndex = colIdx * 3 + rowIdx
                                                TrackRow(track: t) {
                                                    player.play(tiktokTracks, startAt: flatIndex)
                                                }
                                                .frame(width: 310)
                                            }
                                        }
                                    }
                                }
                                .padding(.horizontal, 16)
                            }
                        }
                    } else if loading {
                        HStack {
                            Spacer()
                            ProgressView("Собираем тренды и чарты…")
                                .tint(YM.yellow)
                                .foregroundStyle(YM.textSecondary)
                            Spacer()
                        }
                        .padding(.vertical, 18)
                    }

                    // Чарт всех площадок
                    if !chartTracks.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            SectionHeader(title: "Чарт площадок", subtitle: "Самое популярное сейчас") {
                                NavigationLink(value: TrackListRoute(title: "Чарт площадок", tracks: chartTracks)) {
                                    Text("Все \(chartTracks.count)")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(YM.yellow)
                                }
                            }

                            VStack(spacing: 2) {
                                ForEach(Array(chartTracks.prefix(10).enumerated()), id: \.element.id) { idx, t in
                                    TrackRow(track: t, rank: idx + 1) {
                                        player.play(chartTracks, startAt: idx)
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                    }

                    // Подборки по жанрам
                    VStack(alignment: .leading, spacing: 12) {
                        SectionHeader(title: "Жанры", subtitle: "Сортировка музыки по стилям") {
                            EmptyView()
                        }

                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                            ForEach(Genre.all) { g in
                                NavigationLink(value: g) {
                                    GenreCard(genre: g)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .padding(.bottom, 130)
            }
            .background(YM.bg.ignoresSafeArea())
            .refreshable {
                await reload(force: true)
            }
            .navigationDestination(for: Genre.self) { g in
                GenreDetailView(genre: g)
            }
            .navigationDestination(for: TrackListRoute.self) { route in
                TrackListView(title: route.title, tracks: route.tracks, numbered: true)
            }
            .sheet(isPresented: $showEQ) {
                EqualizerView()
            }
            .sheet(isPresented: $showImporter) {
                ImportPlaylistSheet()
            }
            .task {
                await reload(force: false)
            }
        }
    }

    private func reload(force: Bool) async {
        guard force || (tiktokTracks.isEmpty && chartTracks.isEmpty) else { return }
        loading = true
        async let tt = MusicAggregator.tiktokHits()
        async let ch = MusicAggregator.chart()
        let (tRes, cRes) = await (tt, ch)
        if !tRes.isEmpty { tiktokTracks = tRes }
        if !cRes.isEmpty { chartTracks = cRes }
        loading = false
    }
}

private struct QuickCollectionTile: View {
    let icon: String
    let iconColor: Color
    let title: String
    let subtitle: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(iconColor)
                .frame(width: 42, height: 42)
                .background(iconColor.opacity(0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(YM.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(YM.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(YM.stroke, lineWidth: 0.8)
        )
    }
}

struct SectionHeader<Trailing: View>: View {
    let title: String
    var subtitle: String? = nil
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 21, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(YM.textSecondary)
                }
            }
            Spacer()
            trailing()
        }
    }
}
