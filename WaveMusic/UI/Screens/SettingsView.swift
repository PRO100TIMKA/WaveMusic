import SwiftUI

struct SettingsView: View {
    @ObservedObject private var eq = PlayerEngine.shared.equalizer
    @ObservedObject private var player = PlayerEngine.shared

    @AppStorage(AppSettings.priorityKey) private var priority = AppSettings.defaultPriority
    @AppStorage(AppSettings.pipedKey) private var pipedText = AppSettings.defaultPiped
    @AppStorage(AppSettings.invidiousKey) private var invidiousText = AppSettings.defaultInvidious
    @AppStorage(AppSettings.spotifyIdKey) private var spotifyId = ""
    @AppStorage(AppSettings.spotifySecretKey) private var spotifySecret = ""
    @AppStorage(AppSettings.cacheLimitKey) private var cacheLimitMB = 1024

    @State private var showEQ = false
    @State private var showMirrorsEditor = false
    @State private var checkingHealth = false
    @State private var healthResults: [SourceHealth.Result] = []
    @State private var cacheBytes: Int64 = 0
    @State private var downloadsBytes: Int64 = 0

    var body: some View {
        NavigationStack {
            List {
                // Звук, эквалайзер и Bluetooth / динамики
                Section("Звук и устройства") {
                    Button {
                        showEQ = true
                    } label: {
                        HStack {
                            Label("Эквалайзер", systemImage: "slider.vertical.3")
                                .foregroundStyle(.white)
                            Spacer()
                            Text(eq.enabled ? eq.presetName : "Выкл.")
                                .foregroundStyle(eq.enabled ? YM.yellow : YM.textMuted)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(YM.textMuted)
                        }
                    }
                    .listRowBackground(YM.surface)

                    HStack {
                        Label("Вывод звука", systemImage: player.outputIcon)
                            .foregroundStyle(.white)
                        Spacer()
                        AudioRouteButton(compact: true)
                    }
                    .listRowBackground(YM.surface)
                }

                // Работа в России без VPN
                Section {
                    Picker("Приоритет потока", selection: $priority) {
                        Text("SoundCloud → YouTube → Audius").tag("soundcloud,youtube,audius")
                        Text("YouTube → SoundCloud → Audius").tag("youtube,soundcloud,audius")
                        Text("Audius → SoundCloud → YouTube").tag("audius,soundcloud,youtube")
                    }
                    .foregroundStyle(.white)
                    .tint(YM.yellow)
                    .listRowBackground(YM.surface)

                    Button {
                        showMirrorsEditor = true
                    } label: {
                        HStack {
                            Label("Зеркала YouTube (Piped / Invidious)", systemImage: "globe")
                                .foregroundStyle(.white)
                            Spacer()
                            Text("\(AppSettings.pipedInstances.count + AppSettings.invidiousInstances.count)")
                                .foregroundStyle(YM.textSecondary)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(YM.textMuted)
                        }
                    }
                    .listRowBackground(YM.surface)

                    Button {
                        runHealthCheck()
                    } label: {
                        HStack {
                            Label("Проверить доступность без VPN", systemImage: "bolt.horizontal.circle.fill")
                                .foregroundStyle(YM.yellow)
                            Spacer()
                            if checkingHealth {
                                ProgressView().tint(YM.yellow)
                            }
                        }
                    }
                    .disabled(checkingHealth)
                    .listRowBackground(YM.surface)

                    ForEach(healthResults) { r in
                        HStack {
                            Circle()
                                .fill(r.ok ? YM.green : YM.red)
                                .frame(width: 9, height: 9)
                            Text(r.name)
                                .font(.system(size: 14))
                                .foregroundStyle(.white)
                            Spacer()
                            Text(r.ok ? "\(r.ms) мс" : "недоступно")
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(r.ok ? YM.green : YM.textMuted)
                        }
                        .listRowBackground(YM.surface)
                    }
                } header: {
                    Text("Работа без VPN в РФ")
                } footer: {
                    Text("SoundCloud, Audius, Deezer и зеркала Piped/Invidious отдают аудио напрямую через HTTPS-прокси без обращения к замедленным серверам googlevideo.")
                }

                // Ключи Spotify (опционально)
                Section {
                    TextField("Spotify Client ID", text: $spotifyId)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .foregroundStyle(.white)
                        .listRowBackground(YM.surface)

                    SecureField("Spotify Client Secret", text: $spotifySecret)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .foregroundStyle(.white)
                        .listRowBackground(YM.surface)
                } header: {
                    Text("Spotify API (по желанию)")
                } footer: {
                    Text("Нужно только для прямого поиска и импорта плейлистов из Spotify. Воспроизведение найденных треков идёт через SoundCloud и YouTube.")
                }

                // Хранилище и кэш
                Section("Память и офлайн") {
                    HStack {
                        Text("Скачанные треки")
                            .foregroundStyle(.white)
                        Spacer()
                        Text(formatBytes(downloadsBytes))
                            .foregroundStyle(YM.textSecondary)
                    }
                    .listRowBackground(YM.surface)

                    HStack {
                        Text("Потоковый кэш")
                            .foregroundStyle(.white)
                        Spacer()
                        Text(formatBytes(cacheBytes))
                            .foregroundStyle(YM.textSecondary)
                    }
                    .listRowBackground(YM.surface)

                    Picker("Лимит кэша", selection: $cacheLimitMB) {
                        Text("512 МБ").tag(512)
                        Text("1 ГБ").tag(1024)
                        Text("2 ГБ").tag(2048)
                        Text("4 ГБ").tag(4096)
                    }
                    .foregroundStyle(.white)
                    .tint(YM.yellow)
                    .listRowBackground(YM.surface)

                    Button(role: .destructive) {
                        Storage.clear(Storage.cacheDir)
                        refreshStorage()
                        player.toast = "Потоковый кэш очищен"
                    } label: {
                        Text("Очистить потоковый кэш")
                    }
                    .listRowBackground(YM.surface)
                }

                Section("О приложении") {
                    HStack {
                        Text("Wave Music")
                            .foregroundStyle(.white)
                        Spacer()
                        Text("v1.0 · Feather IPA")
                            .foregroundStyle(YM.textMuted)
                    }
                    .listRowBackground(YM.surface)
                }
            }
            .scrollContentBackground(.hidden)
            .background(YM.bg.ignoresSafeArea())
            .navigationTitle("Настройки")
            .navigationBarTitleDisplayMode(.large)
            .sheet(isPresented: $showEQ) {
                EqualizerView()
            }
            .sheet(isPresented: $showMirrorsEditor) {
                MirrorsEditorSheet(pipedText: $pipedText, invidiousText: $invidiousText)
            }
            .onAppear {
                refreshStorage()
            }
        }
    }

    private func runHealthCheck() {
        checkingHealth = true
        Task {
            healthResults = await SourceHealth.checkAll()
            checkingHealth = false
        }
    }

    private func refreshStorage() {
        cacheBytes = Storage.size(of: Storage.cacheDir)
        downloadsBytes = Storage.size(of: Storage.downloadsDir)
    }

    private func formatBytes(_ bytes: Int64) -> String {
        let f = ByteCountFormatter()
        f.allowedUnits = [.useMB, .useGB]
        f.countStyle = .file
        return f.string(fromByteCount: bytes)
    }
}

private struct MirrorsEditorSheet: View {
    @Binding var pipedText: String
    @Binding var invidiousText: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("По одному адресу на строку (https://…). Если одно зеркало недоступно, плеер автоматически переключается на следующее.")
                        .font(.system(size: 13))
                        .foregroundStyle(YM.textSecondary)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Piped API зеркала")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(YM.yellow)
                        TextEditor(text: $pipedText)
                            .font(.system(size: 13, design: .monospaced))
                            .foregroundStyle(.white)
                            .scrollContentBackground(.hidden)
                            .padding(10)
                            .frame(height: 150)
                            .background(YM.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Invidious зеркала")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(YM.yellow)
                        TextEditor(text: $invidiousText)
                            .font(.system(size: 13, design: .monospaced))
                            .foregroundStyle(.white)
                            .scrollContentBackground(.hidden)
                            .padding(10)
                            .frame(height: 140)
                            .background(YM.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }

                    Button("Вернуть список по умолчанию") {
                        pipedText = AppSettings.defaultPiped
                        invidiousText = AppSettings.defaultInvidious
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(YM.yellow)
                }
                .padding(16)
            }
            .background(YM.bg.ignoresSafeArea())
            .navigationTitle("Зеркала YouTube")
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
