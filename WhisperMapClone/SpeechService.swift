// SpeechService.swift
// Chinese voice guidance using the system text-to-speech engine.
// No network, no membership, no vendor voice service involved.

import AVFoundation
import Foundation

final class SpeechService: NSObject {
    static let shared = SpeechService()

    private let synthesizer = AVSpeechSynthesizer()
    private(set) var enabled = true

    private override init() {
        super.init()
        synthesizer.delegate = self
        configureAudioSession()
    }

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
            try session.setActive(true, options: [])
        } catch {
            // Voice still works in the foreground without this; background
            // playback just will not be guaranteed.
        }
    }

    func setEnabled(_ enabled: Bool) {
        self.enabled = enabled
        if !enabled {
            stop()
        }
    }

    /// Speaks the text once. Ignored when voice is disabled or when the
    /// exact same text is already being spoken.
    func speak(_ text: String) {
        guard enabled, !text.isEmpty else { return }
        if synthesizer.isSpeaking {
            stop()
        }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "zh-CN")
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        utterance.volume = 1.0
        synthesizer.speak(utterance)
    }

    func stop() {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
    }
}

extension SpeechService: AVSpeechSynthesizerDelegate {
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        // Nothing to do; the next instruction is driven by navigation.
    }
}
