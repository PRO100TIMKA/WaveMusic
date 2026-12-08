import AVFoundation
import MediaPlayer
import SwiftUI
import UIKit
import Combine

enum RepeatMode: Int {
    case off, all, one
}

/// Отдельный объект для времени воспроизведения, чтобы списки не перерисовывались 4 раза в секунду.
@MainActor
final class PlaybackClock: ObservableObject {
    @Published var time: TimeInterval = 0
}

/// Аудиодвижок: AVAudioEngine → AVAudioPlayerNode → эквалайзер → выход.
/// Треки сначала скачиваются в кэш (это же даёт офлайн и мгновенный повтор).
@MainActor
final class PlayerEngine: ObservableObject {
    static let shared = PlayerEngine()

    @Published private(set) var queue: [Track] = []
    @Published private(set) var index: Int = 0
    @Published private(set) var isPlaying = false
    @Published private(set) var isLoading = false
    @Published private(set) var duration: TimeInterval = 0
    @Published private(set) var shuffled = false
    @Published private(set) var waveMode = false
    @Published var repeatMode: RepeatMode = .off
    @Published var toast: String?
    @Published private(set) var outputName = "iPhone"
    @Published private(set) var outputIcon = "iphone"

    let clock = PlaybackClock()
    let equalizer = Equalizer()

    var current: Track? { queue.indices.contains(index) ? queue[index] : nil }
    var currentTime: TimeInterval { clock.time }
    var upNext: [Track] { index + 1 < queue.count ? Array(queue[(index + 1)...]) : [] }

    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()
    private var file: AVAudioFile?
    private var startFrame: AVAudioFramePosition = 0
    private var loadToken = UUID()
    private var segmentToken = UUID()
    private var loadTask: Task<Void, Never>?
    private var timer: Timer?
    private var originalQueue: [Track] = []
    private var fetchingWave = false
    private var advanceAfterWaveFetch = false
    private var wasPlayingBeforeInterruption = false
    private var wantsPlayback = false
    private var artworkCache: [String: MPMediaItemArtwork] = [:]
    private var observers: [NSObjectProtocol] = []

    private init() {
        engine.attach(node)
        engine.attach(equalizer.unit)
        engine.connect(node, to: equalizer.unit, format: nil)
        engine.connect(equalizer.unit, to: engine.mainMixerNode, format: nil)
        engine.prepare()
        configureSession()
        setupRemoteCommands()
        observeSystem()
        updateRoute()
    }

    // MARK: - Public API

    func play(_ tracks: [Track], startAt i: Int = 0, wave: Bool = false) {
        guard !tracks.isEmpty else { return }
        waveMode = wave
        shuffled = false
        queue = tracks
        originalQueue = tracks
        index = max(0, min(i, tracks.count - 1))
        loadCurrent(autoplay: true)
    }

    func playShuffled(_ tracks: [Track]) {
        guard !tracks.isEmpty else { return }
        play(tracks.shuffled())
        shuffled = true
        originalQueue = tracks
    }

    func playNext(_ t: Track) {
        guard current != nil else { play([t]); return }
        queue.insert(t, at: index + 1)
        if let cur = current, let oi = originalQueue.firstIndex(where: { $0.id == cur.id }) {
            originalQueue.insert(t, at: oi + 1)
        } else {
            originalQueue.append(t)
        }
        toast = "Будет следующим"
    }

    func addToQueue(_ t: Track) {
        guard current != nil else { play([t]); return }
        queue.append(t)
        originalQueue.append(t)
        toast = "Добавлено в очередь"
    }

    func jump(to i: Int) {
        guard queue.indices.contains(i) else { return }
        index = i
        loadCurrent(autoplay: true)
    }

    func removeFromQueue(at offsets: IndexSet) {
        let cur = current
        let ids = offsets.filter { queue.indices.contains($0) && $0 != index }.map { queue[$0].id }
        queue.removeAll { ids.contains($0.id) && $0.id != cur?.id }
        originalQueue.removeAll { ids.contains($0.id) && $0.id != cur?.id }
        if let cur, let i = queue.firstIndex(where: { $0.id == cur.id }) { index = i }
    }

    func moveQueue(from source: IndexSet, to destination: Int) {
        let cur = current
        queue.move(fromOffsets: source, toOffset: destination)
        if let cur, let i = queue.firstIndex(where: { $0.id == cur.id }) { index = i }
    }

    func togglePlay() { isPlaying ? pause() : resume() }

    func resume() {
        guard file != nil else {
            if current != nil {
                if isLoading { wantsPlayback = true } else { loadCurrent(autoplay: true) }
            }
            return
        }
        wantsPlayback = true
        activateSession()
        if !engine.isRunning {
            do { try engine.start() } catch {
                toast = "Ошибка аудио: \(error.localizedDescription)"
                return
            }
        }
        node.play()
        isPlaying = true
        startTimer()
        updateNowPlaying()
    }

    func pause() {
        wantsPlayback = false
        clock.time = computeTime()
        node.pause()
        engine.pause()
        isPlaying = false
        stopTimer()
        updateNowPlaying()
    }

    func next() {
        guard !queue.isEmpty else { return }
        if index < queue.count - 1 {
            index += 1
            loadCurrent(autoplay: true)
        } else if waveMode {
            advanceAfterWaveFetch = true
            ensureWaveQueue(force: true)
        } else if repeatMode == .all {
            index = 0
            loadCurrent(autoplay: true)
        } else {
            pause()
            seek(to: 0)
        }
    }

    func previous() {
        if currentTime > 3 || index == 0 {
            seek(to: 0)
        } else {
            index -= 1
            loadCurrent(autoplay: true)
        }
    }

    func seek(to t: TimeInterval) {
        guard let f = file else { return }
        let sr = f.processingFormat.sampleRate
        let target = max(0, min(t, duration - 0.5))
        let wasPlaying = isPlaying
        segmentToken = UUID()
        node.stop()
        schedule(from: AVAudioFramePosition(target * sr))
        clock.time = target
        if wasPlaying {
            if !engine.isRunning { try? engine.start() }
            node.play()
        }
        updateNowPlaying()
    }

    func toggleShuffle() {
        guard let cur = current else { return }
        if shuffled {
            queue = originalQueue
            index = queue.firstIndex(where: { $0.id == cur.id }) ?? 0
            shuffled = false
        } else {
            originalQueue = queue
            var rest = queue
            rest.remove(at: index)
            queue = [cur] + rest.shuffled()
            index = 0
            shuffled = true
        }
    }

    func cycleRepeat() {
        switch repeatMode {
        case .off: repeatMode = .all
        case .all: repeatMode = .one
        case .one: repeatMode = .off
        }
    }

    /// «Не нравится» в Моей волне — трек больше не попадётся.
    func dislikeCurrent() {
        guard let t = current else { return }
        LibraryStore.shared.dislike(t)
        next()
    }

    // MARK: - Loading

    private func loadCurrent(autoplay: Bool, failures: Int = 0) {
        guard let track = current else { return }
        loadTask?.cancel()
        loadToken = UUID()
        segmentToken = UUID()
        let myToken = loadToken
        wantsPlayback = autoplay
        node.stop()
        file = nil
        isLoading = true
        clock.time = 0
        duration = track.duration
        startFrame = 0
        updateNowPlaying()
        LibraryStore.shared.addToHistory(track)

        loadTask = Task { [weak self] in
            do {
                let url = try await StreamResolver.shared.localFile(for: track)
                guard let self, self.loadToken == myToken else { return }
                try self.start(url: url, autoplay: self.wantsPlayback)
                self.isLoading = false
                self.prefetchNext()
                self.ensureWaveQueue()
            } catch {
                guard let self, self.loadToken == myToken, !Task.isCancelled else { return }
                self.isLoading = false
                self.toast = "Не удалось загрузить «\(track.title)»"
                if failures < 4, self.index < self.queue.count - 1 {
                    self.index += 1
                    self.loadCurrent(autoplay: self.wantsPlayback, failures: failures + 1)
                } else {
                    self.isPlaying = false
                    self.updateNowPlaying()
                }
            }
        }
    }

    private func start(url: URL, autoplay: Bool) throws {
        let f = try AVAudioFile(forReading: url)
        file = f
        duration = Double(f.length) / f.processingFormat.sampleRate
        let format = f.processingFormat
        if node.outputFormat(forBus: 0) != format {
            let wasRunning = engine.isRunning
            engine.stop()
            engine.disconnectNodeOutput(node)
            engine.disconnectNodeOutput(equalizer.unit)
            engine.connect(node, to: equalizer.unit, format: format)
            engine.connect(equalizer.unit, to: engine.mainMixerNode, format: format)
            engine.prepare()
            if wasRunning && !autoplay { try? engine.start() }
        }
        schedule(from: 0)
        if autoplay {
            resume()
        } else {
            updateNowPlaying()
        }
    }

    private func schedule(from frame: AVAudioFramePosition) {
        guard let f = file else { return }
        let start = max(0, min(frame, f.length))
        startFrame = start
        let count = AVAudioFrameCount(max(0, f.length - start))
        guard count > 0 else { return }
        let token = segmentToken
        node.scheduleSegment(f, startingFrame: start, frameCount: count, at: nil,
                             completionCallbackType: .dataPlayedBack) { [weak self] _ in
            Task { @MainActor in self?.segmentFinished(token: token) }
        }
    }

    private func segmentFinished(token: UUID) {
        guard token == segmentToken, file != nil else { return }
        if repeatMode == .one {
            seek(to: 0)
            if !isPlaying { resume() }
        } else {
            next()
        }
    }

    private func prefetchNext() {
        let i = index + 1
        guard queue.indices.contains(i) else { return }
        let t = queue[i]
        Task.detached(priority: .utility) {
            _ = try? await StreamResolver.shared.localFile(for: t)
        }
    }

    // MARK: - My Wave

    private func ensureWaveQueue(force: Bool = false) {
        guard waveMode, !fetchingWave else { return }
        guard force || queue.count - index <= 3 else { return }
        fetchingWave = true
        Task { [weak self] in
            let more = await WaveController.shared.nextBatch()
            guard let self else { return }
            let existing = Set(self.queue.map(\.dedupeKey))
            let fresh = more.filter { !existing.contains($0.dedupeKey) }
            self.queue.append(contentsOf: fresh)
            self.originalQueue.append(contentsOf: fresh)
            self.fetchingWave = false
            if self.advanceAfterWaveFetch {
                self.advanceAfterWaveFetch = false
                if self.index < self.queue.count - 1 {
                    self.index += 1
                    self.loadCurrent(autoplay: true)
                } else {
                    self.toast = "Волна не загрузилась — проверьте сеть"
                    self.pause()
                }
            }
        }
    }

    // MARK: - Time

    private func computeTime() -> TimeInterval {
        guard let f = file else { return clock.time }
        let sr = f.processingFormat.sampleRate
        var t = Double(startFrame) / sr
        if let nt = node.lastRenderTime, nt.isSampleTimeValid,
           let pt = node.playerTime(forNodeTime: nt), pt.sampleTime >= 0 {
            t += Double(pt.sampleTime) / pt.sampleRate
        }
        return min(max(0, t), duration)
    }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        guard isPlaying else { return }
        clock.time = computeTime()
    }

    // MARK: - Audio session

    private func configureSession() {
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(.playback, mode: .default, options: [])
    }

    private func activateSession() {
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    private func updateRoute() {
        guard let out = AVAudioSession.sharedInstance().currentRoute.outputs.first else {
            outputName = "Динамик iPhone"
            outputIcon = "iphone"
            return
        }
        let type = out.portType
        outputName = out.portName
        if type == .bluetoothA2DP || type == .bluetoothLE || type == .bluetoothHFP || type == .headphones {
            outputIcon = "headphones"
        } else if type == .airPlay {
            outputIcon = "airplayaudio"
        } else if type == .carAudio {
            outputIcon = "car.fill"
        } else if type == .HDMI {
            outputIcon = "tv"
        } else {
            outputIcon = "iphone"
            outputName = "Динамик iPhone"
        }
    }

    private func observeSystem() {
        let nc = NotificationCenter.default
        observers.append(nc.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] n in
            let type = n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let opts = n.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt
            Task { @MainActor in self?.handleInterruption(typeRaw: type, optionsRaw: opts) }
        })
        observers.append(nc.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] n in
            let reason = n.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            Task { @MainActor in self?.handleRouteChange(reasonRaw: reason) }
        })
        observers.append(nc.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.handleConfigurationChange() }
        })
    }

    private func handleInterruption(typeRaw: UInt?, optionsRaw: UInt?) {
        guard let raw = typeRaw, let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        switch type {
        case .began:
            wasPlayingBeforeInterruption = isPlaying
            if isPlaying { pause() }
        case .ended:
            let opts = AVAudioSession.InterruptionOptions(rawValue: optionsRaw ?? 0)
            if opts.contains(.shouldResume), wasPlayingBeforeInterruption { resume() }
            wasPlayingBeforeInterruption = false
        @unknown default:
            break
        }
    }

    private func handleRouteChange(reasonRaw: UInt?) {
        updateRoute()
        if let raw = reasonRaw,
           AVAudioSession.RouteChangeReason(rawValue: raw) == .oldDeviceUnavailable,
           isPlaying {
            pause() // наушники отключились — ставим на паузу, как в Яндекс Музыке
        }
    }

    private func handleConfigurationChange() {
        guard let f = file else { return }
        let t = computeTime()
        let was = isPlaying
        segmentToken = UUID()
        node.stop()
        engine.connect(node, to: equalizer.unit, format: f.processingFormat)
        engine.connect(equalizer.unit, to: engine.mainMixerNode, format: f.processingFormat)
        engine.prepare()
        schedule(from: AVAudioFramePosition(t * f.processingFormat.sampleRate))
        clock.time = t
        if was {
            do {
                try engine.start()
                node.play()
            } catch {
                isPlaying = false
            }
        }
    }

    // MARK: - Lock screen / Control Center

    private func setupRemoteCommands() {
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.resume() }
            return .success
        }
        c.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.pause() }
            return .success
        }
        c.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.togglePlay() }
            return .success
        }
        c.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.next() }
            return .success
        }
        c.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.previous() }
            return .success
        }
        c.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let e = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            let t = e.positionTime
            Task { @MainActor in self?.seek(to: t) }
            return .success
        }
    }

    private func updateNowPlaying() {
        guard let t = current else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: t.title,
            MPMediaItemPropertyArtist: t.artist,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: clock.time,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
        ]
        if let album = t.album { info[MPMediaItemPropertyAlbumTitle] = album }
        if let art = artworkCache[t.id] {
            info[MPMediaItemPropertyArtwork] = art
        } else if let url = t.artworkURL {
            let id = t.id
            Task { [weak self] in
                guard let img = await ImagePipeline.shared.load(url), let self else { return }
                self.artworkCache[id] = Self.makeArtwork(img)
                if self.artworkCache.count > 50 { self.artworkCache.removeAll() ; self.artworkCache[id] = Self.makeArtwork(img) }
                if self.current?.id == id { self.updateNowPlaying() }
            }
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    nonisolated private static func makeArtwork(_ img: UIImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: img.size) { _ in img }
    }
}
