import Foundation
import AVFoundation
import Combine

struct EQPreset: Identifiable, Hashable {
    let name: String
    let gains: [Float]
    var id: String { name }

    static let flat = EQPreset(name: "Обычный", gains: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
    static let all: [EQPreset] = [
        flat,
        EQPreset(name: "Бас", gains: [6, 5, 4, 2, 0, 0, 0, 0, 0, 0]),
        EQPreset(name: "Супербас", gains: [9, 8, 6, 3, 0, -1, -1, 0, 0, 0]),
        EQPreset(name: "Высокие", gains: [0, 0, 0, 0, 0, 1, 2, 4, 5, 6]),
        EQPreset(name: "Вокал", gains: [-2, -2, -1, 1, 3, 4, 3, 1, 0, -1]),
        EQPreset(name: "Поп", gains: [-1, 0, 2, 3, 4, 3, 1, 0, -1, -1]),
        EQPreset(name: "Рок", gains: [5, 4, 2, 0, -1, -1, 1, 3, 4, 5]),
        EQPreset(name: "Хип-хоп", gains: [6, 5, 2, 3, -1, -1, 1, 0, 2, 3]),
        EQPreset(name: "Электроника", gains: [5, 4, 1, 0, -2, 1, 0, 2, 4, 5]),
        EQPreset(name: "Джаз", gains: [3, 2, 1, 2, -1, -1, 0, 1, 2, 3]),
        EQPreset(name: "Классика", gains: [4, 3, 2, 1, -1, -1, 0, 2, 3, 4]),
        EQPreset(name: "Громкость", gains: [5, 3, 0, 0, -1, 0, 0, 0, 3, 4]),
        EQPreset(name: "Наушники", gains: [3, 2, 0, -1, 0, 1, 2, 3, 2, 1]),
    ]
}

/// 10-полосный эквалайзер на AVAudioUnitEQ.
final class Equalizer: ObservableObject {
    static let frequencies: [Float] = [32, 64, 125, 250, 500, 1000, 2000, 4000, 8000, 16000]
    static let labels = ["32", "64", "125", "250", "500", "1K", "2K", "4K", "8K", "16K"]
    static let range: ClosedRange<Float> = -12...12

    let unit = AVAudioUnitEQ(numberOfBands: 10)

    @Published private(set) var gains: [Float]
    @Published var enabled: Bool { didSet { apply(); save() } }
    @Published private(set) var presetName: String

    init() {
        let d = UserDefaults.standard
        let stored = (d.array(forKey: "eq.gains") as? [NSNumber])?.map { $0.floatValue }
        gains = (stored?.count == 10) ? stored! : EQPreset.flat.gains
        enabled = d.object(forKey: "eq.enabled") as? Bool ?? false
        presetName = d.string(forKey: "eq.preset") ?? EQPreset.flat.name

        for (i, band) in unit.bands.enumerated() {
            band.frequency = Self.frequencies[i]
            band.filterType = i == 0 ? .lowShelf : (i == 9 ? .highShelf : .parametric)
            band.bandwidth = 1.0
            band.bypass = false
        }
        apply()
    }

    func setGain(_ value: Float, at index: Int) {
        guard gains.indices.contains(index) else { return }
        gains[index] = min(max(value, Self.range.lowerBound), Self.range.upperBound)
        presetName = "Свой"
        apply()
        save()
    }

    func apply(preset: EQPreset) {
        gains = preset.gains
        presetName = preset.name
        if preset != .flat { enabled = true } else { apply(); save() }
    }

    private func apply() {
        for (i, band) in unit.bands.enumerated() { band.gain = gains[i] }
        // Небольшой запас по громкости, чтобы усиление полос не давало клиппинг.
        let maxBoost = gains.max() ?? 0
        unit.globalGain = enabled ? -max(0, maxBoost) * 0.5 : 0
        unit.bypass = !enabled
    }

    private func save() {
        let d = UserDefaults.standard
        d.set(gains.map { NSNumber(value: $0) }, forKey: "eq.gains")
        d.set(enabled, forKey: "eq.enabled")
        d.set(presetName, forKey: "eq.preset")
    }
}
