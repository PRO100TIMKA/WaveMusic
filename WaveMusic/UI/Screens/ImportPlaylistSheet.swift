import SwiftUI
import UIKit

/// Импорт плейлистов и альбомов по ссылке с Яндекс Музыки, SoundCloud, YouTube Music, Deezer и Spotify.
struct ImportPlaylistSheet: View {
    @ObservedObject private var library = LibraryStore.shared
    @Environment(\.dismiss) private var dismiss

    @State private var link = ""
    @State private var downloadImmediately = false
    @State private var isImporting = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Перенос музыки со всех площадок")
                            .font(.system(size: 20, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                        Text("Вставьте ссылку на публичный плейлист или альбом — Wave перенесёт все треки и автоматически подберёт полные аудиоверсии без VPN.")
                            .font(.system(size: 13))
                            .foregroundStyle(YM.textSecondary)
                    }

                    // Поддерживаемые сервисы
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach([MusicSource.yandex, .soundcloud, .youtube, .deezer, .spotify]) { src in
                                HStack(spacing: 6) {
                                    SourceBadge(source: src)
                                    Text(src.title)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(YM.textPrimary)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(YM.surfaceElevated, in: Capsule())
                            }
                        }
                    }

                    // Поле ссылки
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            TextField("https://music.yandex.ru/... или soundcloud.com/...", text: $link)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .keyboardType(.URL)
                                .font(.system(size: 14))
                                .foregroundStyle(.white)

                            if !link.isEmpty {
                                Button { link = "" } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(YM.textMuted)
                                }
                            }
                        }
                        .padding(14)
                        .background(YM.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(YM.stroke, lineWidth: 1)
                        )

                        Button {
                            if let clip = UIPasteboard.general.string {
                                link = clip.trimmingCharacters(in: .whitespacesAndNewlines)
                            }
                        } label: {
                            Label("Вставить из буфера обмена", systemImage: "doc.on.clipboard")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(YM.yellow)
                        }
                    }

                    Toggle(isOn: $downloadImmediately) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Сразу скачать все треки офлайн")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.white)
                            Text("Плейлист будет работать даже без интернета")
                                .font(.system(size: 12))
                                .foregroundStyle(YM.textSecondary)
                        }
                    }
                    .tint(YM.yellow)
                    .padding(14)
                    .background(YM.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                    if let errorMessage {
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(YM.red)
                            Text(errorMessage)
                                .font(.system(size: 13))
                                .foregroundStyle(.white)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(YM.red.opacity(0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }

                    Button {
                        runImport()
                    } label: {
                        HStack(spacing: 10) {
                            if isImporting {
                                ProgressView().tint(.black)
                            } else {
                                Image(systemName: "square.and.arrow.down")
                            }
                            Text(isImporting ? "Импортируем…" : "Импортировать плейлист")
                                .fontWeight(.bold)
                        }
                        .font(.system(size: 16))
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(
                            link.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isImporting
                            ? YM.yellow.opacity(0.4)
                            : YM.yellow,
                            in: Capsule()
                        )
                    }
                    .disabled(link.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isImporting)

                    // Примеры ссылок
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Поддерживаемые форматы ссылок:")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(YM.textSecondary)
                        Text("• Яндекс Музыка: music.yandex.ru/users/.../playlists/... или /album/...\n• SoundCloud: soundcloud.com/.../sets/... или ссылка на трек\n• YouTube Music: music.youtube.com/playlist?list=...\n• Deezer: deezer.com/playlist/... или /album/...\n• Spotify: open.spotify.com/playlist/... (при добавленных ключах API в Настройках)")
                            .font(.system(size: 12))
                            .foregroundStyle(YM.textMuted)
                            .lineSpacing(3)
                    }
                }
                .padding(20)
            }
            .background(YM.bg.ignoresSafeArea())
            .navigationTitle("Импорт плейлиста")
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

    private func runImport() {
        errorMessage = nil
        isImporting = true
        Task {
            do {
                let res = try await MusicAggregator.importPlaylist(link)
                guard !res.tracks.isEmpty else {
                    errorMessage = "Плейлист пуст или закрыт настройками приватности"
                    isImporting = false
                    return
                }
                let pl = library.createPlaylist(title: res.title, tracks: res.tracks, source: res.source)
                if downloadImmediately {
                    library.downloadAll(res.tracks)
                } else {
                    PlayerEngine.shared.toast = "Импортирован «\(pl.title)» (\(res.tracks.count) тр.)"
                }
                isImporting = false
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
                isImporting = false
            }
        }
    }
}
