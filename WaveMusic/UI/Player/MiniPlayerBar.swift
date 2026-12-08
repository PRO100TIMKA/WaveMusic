import SwiftUI
import UIKit

struct MiniPlayerBar: View {
    @ObservedObject private var player = PlayerEngine.shared
    @ObservedObject private var library = LibraryStore.shared
    let onExpand: () -> Void

    @State private var dragOffset: CGFloat = 0

    var body: some View {
        if let track = player.current {
            VStack(spacing: 0) {
                MiniProgressLine(duration: player.duration)

                HStack(spacing: 12) {
                    ArtworkView(url: track.artworkURL, radius: 9, symbolSize: 16)
                        .frame(width: 44, height: 44)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            if player.waveMode {
                                Image(systemName: "waveform")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(YM.yellow)
                            }
                            Text(track.title)
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(YM.textPrimary)
                                .lineLimit(1)
                        }

                        HStack(spacing: 5) {
                            if player.outputIcon != "iphone" {
                                Image(systemName: player.outputIcon)
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(YM.yellow)
                            }
                            Text(track.artist)
                                .font(.system(size: 12))
                                .foregroundStyle(YM.textSecondary)
                                .lineLimit(1)
                        }
                    }
                    .offset(x: dragOffset * 0.25)

                    Spacer(minLength: 4)

                    Button {
                        library.toggleLike(track)
                    } label: {
                        Image(systemName: library.isLiked(track) ? "heart.fill" : "heart")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(library.isLiked(track) ? YM.red : YM.textPrimary)
                            .frame(width: 36, height: 38)
                    }
                    .buttonStyle(.plain)

                    Button {
                        player.togglePlay()
                    } label: {
                        ZStack {
                            if player.isLoading {
                                ProgressView()
                                    .tint(YM.yellow)
                            } else {
                                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                                    .font(.system(size: 20, weight: .bold))
                                    .foregroundStyle(YM.textPrimary)
                            }
                        }
                        .frame(width: 38, height: 38)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color(hex: 0x1A1A22).opacity(0.96))
                    .shadow(color: .black.opacity(0.45), radius: 14, y: 6)
            )
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.09), lineWidth: 0.8)
            )
            .contentShape(Rectangle())
            .onTapGesture(perform: onExpand)
            .gesture(
                DragGesture(minimumDistance: 20)
                    .onChanged { v in
                        if abs(v.translation.width) > abs(v.translation.height) {
                            dragOffset = v.translation.width
                        }
                    }
                    .onEnded { v in
                        defer { withAnimation(.spring()) { dragOffset = 0 } }
                        if v.translation.height < -40 {
                            onExpand()
                        } else if v.translation.width < -55 {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            player.next()
                        } else if v.translation.width > 55 {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            player.previous()
                        }
                    }
            )
            .padding(.horizontal, 10)
        }
    }
}

private struct MiniProgressLine: View {
    @ObservedObject private var clock = PlayerEngine.shared.clock
    let duration: TimeInterval

    var body: some View {
        GeometryReader { geo in
            let progress = duration > 0 ? min(max(clock.time / duration, 0), 1) : 0
            ZStack(alignment: .leading) {
                Rectangle().fill(Color.white.opacity(0.08))
                Rectangle()
                    .fill(YM.yellow)
                    .frame(width: geo.size.width * progress)
            }
        }
        .frame(height: 2.5)
    }
}
