import SwiftUI
import UIKit

struct EqualizerView: View {
    @ObservedObject private var eq = PlayerEngine.shared.equalizer
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    // Включение + активное устройство вывода
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("10-полосный эквалайзер")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(YM.textPrimary)
                            Text(eq.enabled ? "Пресет: \(eq.presetName)" : "Выключен (чистый звук)")
                                .font(.system(size: 13))
                                .foregroundStyle(eq.enabled ? YM.yellow : YM.textSecondary)
                        }
                        Spacer()
                        Toggle("", isOn: $eq.enabled)
                            .labelsHidden()
                            .tint(YM.yellow)
                    }
                    .padding(16)
                    .background(YM.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                    // Пресеты
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Пресеты")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(YM.textSecondary)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(EQPreset.all) { preset in
                                    let active = eq.presetName == preset.name
                                    Button {
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                                            eq.apply(preset: preset)
                                        }
                                    } label: {
                                        Text(preset.name)
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundStyle(active ? Color.black : YM.textPrimary)
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 9)
                                            .background(active ? YM.yellow : YM.surfaceElevated, in: Capsule())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    // Кривая АЧХ
                    EQCurveView(gains: eq.gains, enabled: eq.enabled)
                        .frame(height: 110)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(YM.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                    // 10 вертикальных ползунков
                    VStack(spacing: 12) {
                        HStack {
                            Text("+12 дБ")
                            Spacer()
                            Text("0 дБ")
                            Spacer()
                            Text("−12 дБ")
                        }
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(YM.textMuted)

                        HStack(spacing: 4) {
                            ForEach(0..<Equalizer.labels.count, id: \.self) { i in
                                EQBandSlider(
                                    label: Equalizer.labels[i],
                                    gain: eq.gains[i],
                                    enabled: eq.enabled
                                ) { newVal in
                                    if !eq.enabled { eq.enabled = true }
                                    eq.setGain(newVal, at: i)
                                }
                            }
                        }
                        .frame(height: 220)
                    }
                    .padding(14)
                    .background(YM.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                    // Вывод звука прямо тут для проверки на наушниках / Bluetooth
                    HStack {
                        Text("Устройство вывода")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(YM.textSecondary)
                        Spacer()
                        AudioRouteButton(compact: true)
                    }
                    .padding(14)
                    .background(YM.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .padding(16)
            }
            .background(YM.bg.ignoresSafeArea())
            .navigationTitle("Эквалайзер")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Сбросить") {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                            eq.apply(preset: .flat)
                        }
                    }
                    .foregroundStyle(YM.textSecondary)
                }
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

private struct EQCurveView: View {
    let gains: [Float]
    let enabled: Bool

    var body: some View {
        Canvas { ctx, size in
            let midY = size.height / 2
            var zeroLine = Path()
            zeroLine.move(to: CGPoint(x: 0, y: midY))
            zeroLine.addLine(to: CGPoint(x: size.width, y: midY))
            ctx.stroke(zeroLine, with: .color(Color.white.opacity(0.1)), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))

            guard gains.count > 1 else { return }
            let step = size.width / CGFloat(gains.count - 1)
            let pts: [CGPoint] = gains.enumerated().map { idx, g in
                let norm = CGFloat(g) / 12.0
                let y = midY - norm * (size.height * 0.42)
                return CGPoint(x: CGFloat(idx) * step, y: y)
            }

            var curve = Path()
            curve.move(to: pts[0])
            for i in 1..<pts.count {
                let prev = pts[i - 1]
                let cur = pts[i]
                let midX = (prev.x + cur.x) / 2
                curve.addCurve(to: cur,
                               control1: CGPoint(x: midX, y: prev.y),
                               control2: CGPoint(x: midX, y: cur.y))
            }

            var fill = curve
            fill.addLine(to: CGPoint(x: size.width, y: size.height))
            fill.addLine(to: CGPoint(x: 0, y: size.height))
            fill.closeSubpath()

            let accent = enabled ? YM.yellow : Color.white.opacity(0.35)
            ctx.fill(
                fill,
                with: .linearGradient(
                    Gradient(colors: [accent.opacity(0.32), accent.opacity(0.0)]),
                    startPoint: CGPoint(x: 0, y: 0),
                    endPoint: CGPoint(x: 0, y: size.height)
                )
            )
            ctx.stroke(curve, with: .color(accent), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))

            for pt in pts {
                let r = CGRect(x: pt.x - 3.5, y: pt.y - 3.5, width: 7, height: 7)
                ctx.fill(Path(ellipseIn: r), with: .color(accent))
            }
        }
    }
}

private struct EQBandSlider: View {
    let label: String
    let gain: Float
    let enabled: Bool
    let onChange: (Float) -> Void

    var body: some View {
        VStack(spacing: 6) {
            Text(String(format: "%+.0f", gain))
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(enabled ? YM.textSecondary : YM.textMuted)

            GeometryReader { geo in
                let h = geo.size.height
                let w = geo.size.width
                let norm = CGFloat((gain + 12) / 24) // 0...1
                let thumbY = (1 - norm) * h
                let midY = h / 2

                ZStack {
                    Capsule()
                        .fill(Color.white.opacity(0.1))
                        .frame(width: 5)

                    // Заполнение от 0 дБ к текущему значению
                    let barHeight = abs(midY - thumbY)
                    let barCenterY = (midY + thumbY) / 2
                    Capsule()
                        .fill(enabled ? YM.yellow : Color.white.opacity(0.3))
                        .frame(width: 5, height: max(2, barHeight))
                        .position(x: w / 2, y: barCenterY)

                    Circle()
                        .fill(enabled ? YM.yellow : Color.white.opacity(0.6))
                        .frame(width: 16, height: 16)
                        .shadow(color: .black.opacity(0.4), radius: 3, y: 1)
                        .position(x: w / 2, y: min(max(8, thumbY), h - 8))
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let clamped = 1.0 - min(max(0, value.location.y / h), 1.0)
                            let db = Float(clamped * 24.0 - 12.0)
                            let rounded = (db * 2).rounded() / 2
                            onChange(rounded)
                        }
                )
            }

            Text(label)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(YM.textSecondary)
        }
        .frame(maxWidth: .infinity)
    }
}
