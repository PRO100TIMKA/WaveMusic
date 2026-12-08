import SwiftUI
import UIKit

extension WaveMood {
    var orbPalette: [Color] {
        switch self {
        case .any:
            return [Color(hex: 0xFED42B), Color(hex: 0xFF3366), Color(hex: 0x8A3FFC), Color(hex: 0xFF6B2C)]
        case .energetic:
            return [Color(hex: 0xFF2E4C), Color(hex: 0xFF7A00), Color(hex: 0xFED42B), Color(hex: 0xFF007A)]
        case .happy:
            return [Color(hex: 0xFED42B), Color(hex: 0xFF8C3B), Color(hex: 0xFF4785), Color(hex: 0x38EF7D)]
        case .calm:
            return [Color(hex: 0x00C9FF), Color(hex: 0x7B61FF), Color(hex: 0x2CE69B), Color(hex: 0x4A00E0)]
        case .sad:
            return [Color(hex: 0x4F46E5), Color(hex: 0x7C3AED), Color(hex: 0x2563EB), Color(hex: 0x9333EA)]
        }
    }
}

/// Живая сфера «Моя волна» в духе Яндекс Музыки.
struct WaveHeroCard: View {
    @ObservedObject private var player = PlayerEngine.shared
    @ObservedObject private var wave = WaveController.shared
    @State private var showSettings = false

    private var isWavePlaying: Bool {
        player.waveMode && player.isPlaying
    }

    private var isBusy: Bool {
        wave.isStarting || (player.waveMode && player.isLoading)
    }

    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { tl in
                    let t = tl.date.timeIntervalSinceReferenceDate * (isWavePlaying ? 1.45 : 0.45)
                    Canvas { ctx, size in
                        let cx = size.width / 2
                        let cy = size.height / 2
                        let baseR = min(size.width, size.height) * 0.36
                        let colors = wave.settings.mood.orbPalette

                        ctx.addFilter(.blur(radius: 36))
                        for i in 0..<colors.count {
                            let angle = t * (0.7 + Double(i) * 0.18) + Double(i) * (.pi / 2)
                            let dx = cos(angle) * baseR * (isWavePlaying ? 0.44 : 0.28)
                            let dy = sin(angle * 1.15) * baseR * (isWavePlaying ? 0.36 : 0.22)
                            let pulse = 1.0 + 0.12 * sin(t * 1.8 + Double(i))
                            let r = baseR * pulse
                            let rect = CGRect(x: cx + dx - r, y: cy + dy - r, width: r * 2, height: r * 2)
                            ctx.fill(
                                Path(ellipseIn: rect),
                                with: .radialGradient(
                                    Gradient(colors: [colors[i].opacity(0.85), colors[i].opacity(0.0)]),
                                    center: CGPoint(x: rect.midX, y: rect.midY),
                                    startRadius: 4,
                                    endRadius: r
                                )
                            )
                        }
                    }
                }
                .frame(height: 235)
                .allowsHitTesting(false)

                VStack(spacing: 12) {
                    Button {
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        if player.waveMode, player.current != nil {
                            player.togglePlay()
                        } else {
                            wave.start()
                        }
                    } label: {
                        HStack(spacing: 10) {
                            if isBusy {
                                ProgressView()
                                    .tint(.white)
                                    .scaleEffect(0.95)
                            } else {
                                Image(systemName: isWavePlaying ? "pause.fill" : "play.fill")
                                    .font(.system(size: 20, weight: .black))
                            }
                            Text("Моя волна")
                                .font(.system(size: 26, weight: .heavy, design: .rounded))
                        }
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.45), radius: 12, y: 4)
                        .padding(.horizontal, 26)
                        .padding(.vertical, 14)
                        .background {
                            Capsule()
                                .fill(.ultraThinMaterial)
                                .opacity(0.35)
                        }
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.24), lineWidth: 1))
                    }
                    .buttonStyle(.plain)

                    Button {
                        showSettings = true
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "slider.horizontal.3")
                                .font(.system(size: 12, weight: .bold))
                            Text("Настроить · \(wave.settings.summary)")
                                .font(.system(size: 13, weight: .semibold))
                                .lineLimit(1)
                        }
                        .foregroundStyle(.white.opacity(0.92))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Color.black.opacity(0.36), in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 0.8))
                    }
                    .buttonStyle(.plain)
                }
            }

            // Быстрые пресеты волны в одно касание (как под сферой Яндекс Музыки)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(WaveMood.allCases.filter { $0 != .any }) { mood in
                        let active = wave.settings.mood == mood
                        Button {
                            wave.settings.mood = active ? .any : mood
                            wave.start()
                        } label: {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(mood.orbPalette.first ?? YM.yellow)
                                    .frame(width: 8, height: 8)
                                Text(mood.title)
                                    .font(.system(size: 13, weight: .semibold))
                            }
                            .foregroundStyle(active ? Color.black : YM.textPrimary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(active ? YM.yellow : YM.surfaceElevated, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }

                    ForEach(WaveCharacter.allCases) { ch in
                        let active = wave.settings.character == ch
                        Button {
                            wave.settings.character = ch
                            wave.start()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: ch.symbol)
                                    .font(.system(size: 11, weight: .bold))
                                Text(ch.title)
                                    .font(.system(size: 13, weight: .semibold))
                            }
                            .foregroundStyle(active ? Color.black : YM.textPrimary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(active ? YM.yellow : YM.surfaceElevated, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
        .sheet(isPresented: $showSettings) {
            WaveSettingsSheet()
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
    }
}

struct WaveSettingsSheet: View {
    @ObservedObject private var wave = WaveController.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    sectionTitle("По характеру")
                    HStack(spacing: 10) {
                        ForEach(WaveCharacter.allCases) { item in
                            let selected = wave.settings.character == item
                            Button {
                                wave.settings.character = item
                            } label: {
                                VStack(spacing: 8) {
                                    Image(systemName: item.symbol)
                                        .font(.system(size: 20, weight: .bold))
                                    Text(item.title)
                                        .font(.system(size: 13, weight: .semibold))
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 16)
                                .foregroundStyle(selected ? Color.black : YM.textPrimary)
                                .background(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .fill(selected ? YM.yellow : YM.surfaceElevated)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    sectionTitle("Под настроение")
                    chipWrap(WaveMood.allCases, selected: wave.settings.mood, title: \.title) {
                        wave.settings.mood = $0
                    }

                    sectionTitle("Под занятие")
                    chipWrap(WaveActivity.allCases, selected: wave.settings.activity, title: \.title) {
                        wave.settings.activity = $0
                    }

                    sectionTitle("По языку")
                    chipWrap(WaveLanguage.allCases, selected: wave.settings.language, title: \.title) {
                        wave.settings.language = $0
                    }
                }
                .padding(20)
                .padding(.bottom, 90)
            }
            .background(YM.bg.ignoresSafeArea())
            .navigationTitle("Настроить волну")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Сбросить") {
                        wave.settings = WaveSettings()
                    }
                    .foregroundStyle(YM.textSecondary)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Готово") { dismiss() }
                        .foregroundStyle(YM.yellow)
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    dismiss()
                    wave.start()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "play.fill")
                        Text("Слушать Мою волну")
                            .fontWeight(.bold)
                    }
                    .font(.system(size: 16))
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(YM.yellow, in: Capsule())
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                }
                .background(.ultraThinMaterial)
            }
        }
        .preferredColorScheme(.dark)
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 17, weight: .bold))
            .foregroundStyle(YM.textPrimary)
    }

    private func chipWrap<T: Identifiable & Equatable>(
        _ items: [T],
        selected: T,
        title: KeyPath<T, String>,
        onSelect: @escaping (T) -> Void
    ) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 105), spacing: 10)], spacing: 10) {
            ForEach(items) { item in
                let active = item == selected
                Button {
                    onSelect(item)
                } label: {
                    Text(item[keyPath: title])
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(active ? Color.black : YM.textPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(active ? YM.yellow : YM.surfaceElevated, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }
}
