import SwiftUI

struct SearchView: View {
    @ObservedObject private var player = PlayerEngine.shared

    @State private var query = ""
    @State private var scope: SearchScope = .all
    @State private var results: [Track] = []
    @State private var isSearching = false
    @State private var recent: [String] = UserDefaults.standard.stringArray(forKey: AppSettings.recentSearchKey) ?? []
    @State private var searchTask: Task<Void, Never>?
    @State private var showImporter = false

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // Поисковая строка
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(YM.textMuted)

                        TextField("Трек, артист, эдит из TikTok…", text: $query)
                            .font(.system(size: 16))
                            .foregroundStyle(.white)
                            .submitLabel(.search)
                            .autocorrectionDisabled()
                            .onSubmit {
                                triggerSearch(immediate: true)
                            }

                        if !query.isEmpty {
                            Button {
                                query = ""
                                results = []
                                searchTask?.cancel()
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(YM.textMuted)
                            }
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(YM.surfaceElevated, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                    .padding(.horizontal, 16)
                    .padding(.top, 8)

                    // Выбор площадки
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(SearchScope.allCases) { item in
                                FilterChip(title: item.title, active: scope == item) {
                                    scope = item
                                    if !trimmedQuery.isEmpty {
                                        triggerSearch(immediate: true)
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                    }

                    if trimmedQuery.isEmpty {
                        // Баннер переноса плейлистов
                        Button {
                            showImporter = true
                        } label: {
                            HStack(spacing: 14) {
                                Image(systemName: "link.badge.plus")
                                    .font(.system(size: 22, weight: .bold))
                                    .foregroundStyle(.black)
                                    .frame(width: 46, height: 46)
                                    .background(YM.yellow, in: RoundedRectangle(cornerRadius: 13, style: .continuous))

                                VStack(alignment: .leading, spacing: 3) {
                                    Text("Перенести плейлист по ссылке")
                                        .font(.system(size: 15, weight: .bold))
                                        .foregroundStyle(.white)
                                    Text("Яндекс Музыка · SoundCloud · YouTube · Deezer · Spotify")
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
                            .overlay(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .strokeBorder(YM.stroke, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, 16)

                        // Недавние запросы
                        if !recent.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Text("Недавние запросы")
                                        .font(.system(size: 16, weight: .bold))
                                        .foregroundStyle(.white)
                                    Spacer()
                                    Button("Очистить") {
                                        recent = []
                                        UserDefaults.standard.removeObject(forKey: AppSettings.recentSearchKey)
                                    }
                                    .font(.system(size: 13))
                                    .foregroundStyle(YM.textSecondary)
                                }

                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 8) {
                                        ForEach(recent, id: \.self) { item in
                                            Button {
                                                query = item
                                                triggerSearch(immediate: true)
                                            } label: {
                                                HStack(spacing: 6) {
                                                    Image(systemName: "clock.arrow.circlepath")
                                                        .font(.system(size: 11))
                                                        .foregroundStyle(YM.textMuted)
                                                    Text(item)
                                                        .font(.system(size: 13, weight: .medium))
                                                        .foregroundStyle(.white)
                                                }
                                                .padding(.horizontal, 12)
                                                .padding(.vertical, 8)
                                                .background(YM.surface, in: Capsule())
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                            }
                            .padding(.horizontal, 16)
                        }

                        // Все жанры
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Все жанры")
                                .font(.system(size: 20, weight: .heavy, design: .rounded))
                                .foregroundStyle(.white)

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
                    } else if isSearching && results.isEmpty {
                        HStack {
                            Spacer()
                            ProgressView("Ищем на площадках…")
                                .tint(YM.yellow)
                                .foregroundStyle(YM.textSecondary)
                            Spacer()
                        }
                        .padding(.top, 50)
                    } else if results.isEmpty {
                        if scope == .spotify && !AppSettings.spotifyConfigured {
                            ContentUnavailablePlaceholder(
                                icon: "key.fill",
                                title: "Spotify API не подключён",
                                subtitle: "Добавьте Client ID и Client Secret в Настройках или ищите во вкладке «Везде» — там уже работают SoundCloud, YouTube, Deezer и Audius."
                            )
                        } else {
                            ContentUnavailablePlaceholder(
                                icon: "magnifyingglass",
                                title: "Ничего не нашлось",
                                subtitle: "Попробуйте изменить запрос или выбрать «Везде»"
                            )
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Найдено: \(results.count)")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(YM.textSecondary)
                                Spacer()
                                if isSearching {
                                    ProgressView().tint(YM.yellow).scaleEffect(0.8)
                                }
                                Button("Слушать всё") {
                                    saveRecent(trimmedQuery)
                                    player.play(results)
                                }
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(YM.yellow)
                            }

                            LazyVStack(spacing: 2) {
                                ForEach(Array(results.enumerated()), id: \.element.id) { idx, t in
                                    TrackRow(track: t) {
                                        saveRecent(trimmedQuery)
                                        player.play(results, startAt: idx)
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                }
                .padding(.bottom, 130)
            }
            .background(YM.bg.ignoresSafeArea())
            .navigationTitle("Поиск")
            .navigationBarTitleDisplayMode(.large)
            .navigationDestination(for: Genre.self) { g in
                GenreDetailView(genre: g)
            }
            .sheet(isPresented: $showImporter) {
                ImportPlaylistSheet()
            }
            .onChange(of: query) { _ in
                triggerSearch(immediate: false)
            }
        }
    }

    private func triggerSearch(immediate: Bool) {
        searchTask?.cancel()
        let q = trimmedQuery
        guard !q.isEmpty else {
            results = []
            isSearching = false
            return
        }
        let currentScope = scope
        searchTask = Task {
            if !immediate {
                try? await Task.sleep(nanoseconds: 380_000_000)
                guard !Task.isCancelled else { return }
            }
            isSearching = true
            let found = await MusicAggregator.search(q, scope: currentScope)
            guard !Task.isCancelled else { return }
            results = found
            isSearching = false
            if immediate { saveRecent(q) }
        }
    }

    private func saveRecent(_ q: String) {
        guard !q.isEmpty else { return }
        recent.removeAll { $0.caseInsensitiveCompare(q) == .orderedSame }
        recent.insert(q, at: 0)
        if recent.count > 12 { recent = Array(recent.prefix(12)) }
        UserDefaults.standard.set(recent, forKey: AppSettings.recentSearchKey)
    }
}
