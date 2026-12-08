import SwiftUI
import AVKit

/// Системный пикер аудиовыхода iOS (Динамик iPhone / Bluetooth-наушники / колонка / AirPlay).
struct NativeRoutePicker: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let v = AVRoutePickerView()
        v.tintColor = .clear
        v.activeTintColor = .clear
        v.prioritizesVideoDevices = false
        v.backgroundColor = .clear
        return v
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}

/// Кнопка выбора аудиоустройства (динамик / Bluetooth / AirPlay) в стиле Яндекс Музыки.
struct AudioRouteButton: View {
    @ObservedObject private var player = PlayerEngine.shared
    var compact: Bool = false

    private var isExternal: Bool {
        player.outputIcon != "iphone"
    }

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: player.outputIcon)
                .font(.system(size: compact ? 13 : 14, weight: .semibold))
                .foregroundStyle(isExternal ? YM.yellow : YM.textPrimary)
            Text(player.outputName)
                .font(.system(size: compact ? 12 : 13, weight: .semibold))
                .foregroundStyle(isExternal ? YM.yellow : YM.textSecondary)
                .lineLimit(1)
        }
        .padding(.horizontal, compact ? 10 : 13)
        .padding(.vertical, compact ? 6 : 8)
        .background(
            Capsule()
                .fill(isExternal ? YM.yellow.opacity(0.14) : YM.surfaceElevated)
        )
        .overlay(
            Capsule()
                .strokeBorder(isExternal ? YM.yellow.opacity(0.4) : YM.stroke, lineWidth: 1)
        )
        .overlay {
            NativeRoutePicker()
        }
        .accessibilityLabel("Устройство вывода звука: \(player.outputName)")
    }
}
