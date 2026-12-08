import SwiftUI
import UIKit
import CryptoKit

enum YM {
    static let bg = Color(hex: 0x0B0B0E)
    static let surface = Color(hex: 0x15151B)
    static let surfaceElevated = Color(hex: 0x1F1F27)
    static let stroke = Color.white.opacity(0.08)
    static let yellow = Color(hex: 0xFED42B)
    static let yellowDeep = Color(hex: 0xFF9F0A)
    static let red = Color(hex: 0xFF335F)
    static let green = Color(hex: 0x30D158)
    static let textPrimary = Color.white
    static let textSecondary = Color.white.opacity(0.62)
    static let textMuted = Color.white.opacity(0.38)
}

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}

extension MusicSource {
    var badgeColor: Color {
        switch self {
        case .youtube: return Color(hex: 0xFF2E4C)
        case .soundcloud: return Color(hex: 0xFF6A00)
        case .audius: return Color(hex: 0xCC0FE0)
        case .spotify: return Color(hex: 0x1ED760)
        case .deezer: return Color(hex: 0xA238FF)
        case .apple: return Color(hex: 0xFA2D48)
        case .yandex: return YM.yellow
        case .local: return Color(hex: 0x38BDF8)
        }
    }
}

/// Загрузчик обложек с кэшем в памяти и на диске + вычислением доминирующего цвета для плеера.
actor ImagePipeline {
    static let shared = ImagePipeline()

    private let memory = NSCache<NSURL, UIImage>()
    private var colorCache: [URL: Color] = [:]
    private var inflight: [URL: Task<UIImage?, Never>] = [:]

    private let diskDir: URL = {
        let d = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Covers", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()

    init() {
        memory.countLimit = 250
        memory.totalCostLimit = 64 * 1024 * 1024
    }

    func cached(_ url: URL) -> UIImage? {
        memory.object(forKey: url as NSURL)
    }

    func load(_ url: URL) async -> UIImage? {
        if let mem = memory.object(forKey: url as NSURL) { return mem }
        if let task = inflight[url] { return await task.value }

        let task = Task<UIImage?, Never> {
            if url.isFileURL {
                guard let data = try? Data(contentsOf: url), let img = UIImage(data: data) else { return nil }
                return img
            }
            let disk = diskFile(for: url)
            if let data = try? Data(contentsOf: disk), let img = UIImage(data: data) {
                return img
            }
            guard let data = try? await HTTP.data(url, timeout: 12),
                  let img = UIImage(data: data) else { return nil }
            try? data.write(to: disk, options: .atomic)
            return img
        }
        inflight[url] = task
        let img = await task.value
        inflight[url] = nil
        if let img {
            memory.setObject(img, forKey: url as NSURL)
        }
        return img
    }

    func dominantColor(for url: URL?) async -> Color {
        guard let url else { return Color(hex: 0x2B2240) }
        if let c = colorCache[url] { return c }
        guard let img = await load(url), let cg = img.cgImage else {
            return Color(hex: 0x2B2240)
        }
        let color = Self.extractColor(cg)
        colorCache[url] = color
        return color
    }

    private func diskFile(for url: URL) -> URL {
        let digest = SHA256.hash(data: Data(url.absoluteString.utf8))
        let name = digest.prefix(16).map { String(format: "%02x", $0) }.joined()
        return diskDir.appendingPathComponent(name + ".img")
    }

    private static func extractColor(_ cg: CGImage) -> Color {
        let size = 12
        var pixels = [UInt8](repeating: 0, count: size * size * 4)
        let space = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &pixels,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: size * 4,
            space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return Color(hex: 0x2B2240)
        }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: size, height: size))

        var rSum = 0.0, gSum = 0.0, bSum = 0.0, weightSum = 0.0
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let r = Double(pixels[i]) / 255.0
            let g = Double(pixels[i + 1]) / 255.0
            let b = Double(pixels[i + 2]) / 255.0
            let maxC = max(r, g, b)
            let minC = min(r, g, b)
            let sat = maxC > 0 ? (maxC - minC) / maxC : 0
            let lum = 0.299 * r + 0.587 * g + 0.114 * b
            let w = (0.25 + sat * 1.8) * (lum > 0.08 && lum < 0.92 ? 1.0 : 0.25)
            rSum += r * w
            gSum += g * w
            bSum += b * w
            weightSum += w
        }
        guard weightSum > 0 else { return Color(hex: 0x2B2240) }
        let r = min(max(rSum / weightSum, 0.12), 0.85)
        let g = min(max(gSum / weightSum, 0.12), 0.85)
        let b = min(max(bSum / weightSum, 0.12), 0.85)
        return Color(.sRGB, red: r, green: g, blue: b, opacity: 1)
    }
}

struct ArtworkView: View {
    let url: URL?
    var radius: CGFloat = 10
    var symbolSize: CGFloat = 20

    @State private var image: UIImage?

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(hex: 0x252532), Color(hex: 0x171720)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .transition(.opacity)
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: symbolSize, weight: .semibold))
                    .foregroundStyle(YM.textMuted)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(Color.white.opacity(0.07), lineWidth: 0.5)
        )
        .task(id: url) {
            guard let url else {
                image = nil
                return
            }
            if let cached = await ImagePipeline.shared.cached(url) {
                image = cached
                return
            }
            let loaded = await ImagePipeline.shared.load(url)
            withAnimation(.easeOut(duration: 0.18)) {
                image = loaded
            }
        }
    }
}

struct SourceBadge: View {
    let source: MusicSource

    var body: some View {
        Text(source.short)
            .font(.system(size: 9, weight: .heavy, design: .rounded))
            .tracking(0.3)
            .foregroundStyle(source == .yandex ? Color.black : Color.white)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(source.badgeColor.opacity(source == .yandex ? 0.95 : 0.85), in: Capsule())
    }
}

/// Анимированные столбики эквалайзера поверх обложки играющего трека.
struct PlayingBarsView: View {
    let isPlaying: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.12, paused: !isPlaying)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            HStack(alignment: .bottom, spacing: 2.5) {
                ForEach(0..<3, id: \.self) { i in
                    let h = isPlaying
                        ? CGFloat(0.32 + 0.68 * abs(sin(t * (3.2 + Double(i) * 0.9) + Double(i) * 1.1)))
                        : CGFloat(0.28)
                    Capsule()
                        .fill(YM.yellow)
                        .frame(width: 3, height: max(4, 15 * h))
                }
            }
        }
    }
}
