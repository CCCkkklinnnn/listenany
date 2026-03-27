import AVFoundation
import Foundation
import MediaPlayer

@MainActor
final class SpeechPlaybackService: NSObject, ObservableObject {
    @Published private(set) var activeDocumentID: UUID?
    @Published private(set) var currentChunkIndex = 0
    @Published private(set) var isPlaying = false
    @Published private(set) var spokenRange: NSRange = .init(location: 0, length: 0)
    @Published var rate: Float = 0.5
    @Published var selectedVoiceIdentifier: String?

    var progressHandler: ((UUID, Int, Int, Float, String?) -> Void)?

    private let synthesizer = AVSpeechSynthesizer()
    private var chunks: [ReadingChunk] = []
    private var currentDocumentTitle = ""

    override init() {
        super.init()
        synthesizer.delegate = self
        configureRemoteCommands()
        observeAudioSession()
    }

    func play(
        document: ImportedDocument,
        startAt chunkIndex: Int? = nil,
        preferredRate: Float? = nil,
        preferredVoiceIdentifier: String? = nil
    ) {
        activeDocumentID = document.id
        currentDocumentTitle = document.title
        chunks = document.chunks
        currentChunkIndex = min(chunkIndex ?? document.playbackProgress.chunkIndex, max(chunks.count - 1, 0))
        rate = preferredRate ?? document.playbackProgress.rate
        selectedVoiceIdentifier = preferredVoiceIdentifier ?? document.playbackProgress.voiceIdentifier

        guard !chunks.isEmpty else { return }
        configureAudioSession()
        synthesizer.stopSpeaking(at: .immediate)
        speakCurrentChunk()
    }

    func togglePlayback() {
        guard activeDocumentID != nil else { return }
        if synthesizer.isPaused {
            synthesizer.continueSpeaking()
            isPlaying = true
            updateNowPlaying()
        } else if synthesizer.isSpeaking {
            synthesizer.pauseSpeaking(at: .word)
            isPlaying = false
            updateNowPlaying()
        } else {
            speakCurrentChunk()
        }
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
        isPlaying = false
        spokenRange = .init(location: 0, length: 0)
    }

    func skipForward() {
        guard currentChunkIndex + 1 < chunks.count else { return }
        currentChunkIndex += 1
        speakCurrentChunk()
    }

    func skipBackward() {
        guard currentChunkIndex > 0 else { return }
        currentChunkIndex -= 1
        speakCurrentChunk()
    }

    func availableVoices() -> [AVSpeechSynthesisVoice] {
        AVSpeechSynthesisVoice.speechVoices().filter { voice in
            voice.language.hasPrefix("zh") || voice.language.hasPrefix("en")
        }
    }

    private func speakCurrentChunk() {
        guard currentChunkIndex >= 0, currentChunkIndex < chunks.count else {
            stop()
            return
        }

        synthesizer.stopSpeaking(at: .immediate)
        let chunk = chunks[currentChunkIndex]
        let utterance = AVSpeechUtterance(string: chunk.text)
        utterance.rate = rate
        utterance.voice = selectedVoiceIdentifier.flatMap(AVSpeechSynthesisVoice.init(identifier:))
            ?? AVSpeechSynthesisVoice(language: "zh-CN")
        utterance.prefersAssistiveTechnologySettings = true
        utterance.preUtteranceDelay = 0.08
        utterance.postUtteranceDelay = 0.18

        spokenRange = .init(location: 0, length: 0)
        synthesizer.speak(utterance)
        isPlaying = true
        updateNowPlaying()
        notifyProgress(characterOffset: 0)
    }

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .spokenAudio, options: [.allowAirPlay, .allowBluetooth])
            try session.setActive(true)
        } catch {
            print("Audio session error: \(error.localizedDescription)")
        }
    }

    private func configureRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            self?.togglePlayback()
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            self?.togglePlayback()
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            self?.skipForward()
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            self?.skipBackward()
            return .success
        }
    }

    private func observeAudioSession() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleAudioInterruption(_:)),
            name: AVAudioSession.interruptionNotification,
            object: nil
        )
    }

    @objc
    private func handleAudioInterruption(_ notification: Notification) {
        guard
            let info = notification.userInfo,
            let typeValue = info[AVAudioSessionInterruptionTypeKey] as? UInt,
            let type = AVAudioSession.InterruptionType(rawValue: typeValue)
        else {
            return
        }

        switch type {
        case .began:
            isPlaying = false
            updateNowPlaying()
        case .ended:
            let optionsValue = info[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            let options = AVAudioSession.InterruptionOptions(rawValue: optionsValue)
            if options.contains(.shouldResume) {
                synthesizer.continueSpeaking()
                isPlaying = true
                updateNowPlaying()
            }
        @unknown default:
            break
        }
    }

    private func updateNowPlaying() {
        guard currentChunkIndex < chunks.count else { return }
        let chunk = chunks[currentChunkIndex]
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: currentDocumentTitle,
            MPMediaItemPropertyArtist: chunk.heading ?? "Document Reader",
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
        ]
        info[MPMediaItemPropertyPlaybackDuration] = chunk.estimatedDuration
        info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = 0
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func notifyProgress(characterOffset: Int) {
        guard let activeDocumentID else { return }
        progressHandler?(activeDocumentID, currentChunkIndex, characterOffset, rate, selectedVoiceIdentifier)
    }
}

extension SpeechPlaybackService: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {}

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            if currentChunkIndex + 1 < chunks.count {
                currentChunkIndex += 1
                speakCurrentChunk()
            } else {
                isPlaying = false
                spokenRange = .init(location: 0, length: 0)
                notifyProgress(characterOffset: 0)
            }
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didPause utterance: AVSpeechUtterance) {
        Task { @MainActor in
            isPlaying = false
            updateNowPlaying()
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didContinue utterance: AVSpeechUtterance) {
        Task { @MainActor in
            isPlaying = true
            updateNowPlaying()
        }
    }

    nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer,
        willSpeakRangeOfSpeechString characterRange: NSRange,
        utterance: AVSpeechUtterance
    ) {
        Task { @MainActor in
            spokenRange = characterRange
            notifyProgress(characterOffset: characterRange.location)
        }
    }
}
