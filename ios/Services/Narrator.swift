//
//  Narrator.swift
//  Culture & Mind — Services
//
//  One voice for the whole app.
//  • VoiceOver ON  → post a VoiceOver announcement, so speech uses her own
//                    VoiceOver voice and rate and never talks over VoiceOver.
//  • VoiceOver OFF → speak with AVSpeechSynthesizer, preferring the best
//                    installed English voice (Premium > Enhanced > default).
//

import AVFoundation
import SwiftUI
import UIKit

@MainActor
final class Narrator {

    static let shared = Narrator()

    private let synthesizer = AVSpeechSynthesizer()
    private lazy var voice: AVSpeechSynthesisVoice? = Self.bestEnglishVoice()

    /// 0.0–1.0. AVSpeechUtteranceDefaultSpeechRate is 0.5; slightly slower suits dense content.
    var rate: Float = 0.47

    private init() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
    }

    /// - Parameters:
    ///   - interrupt: stop whatever is being said first (true for responses to gestures).
    ///   - delay: lets VoiceOver finish reading a focused element before the announcement.
    ///   - alsoWithVoiceOver: pass false for screen introductions that VoiceOver
    ///     already reads from the focused element, to avoid hearing them twice.
    func say(_ text: String, interrupt: Bool = true, delay: TimeInterval = 0, alsoWithVoiceOver: Bool = true) {
        guard !text.isEmpty else { return }
        if !alsoWithVoiceOver && UIAccessibility.isVoiceOverRunning { return }
        if delay > 0 {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(delay))
                self.speakNow(text, interrupt: interrupt)
            }
        } else {
            speakNow(text, interrupt: interrupt)
        }
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
    }

    private func speakNow(_ text: String, interrupt: Bool) {
        if UIAccessibility.isVoiceOverRunning {
            var announcement = AttributedString(text)
            // High priority interrupts current VoiceOver speech; default queues behind it.
            announcement.accessibilitySpeechAnnouncementPriority = interrupt ? .high : .default
            AccessibilityNotification.Announcement(announcement).post()
        } else {
            if interrupt, synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .immediate) }
            let utterance = AVSpeechUtterance(string: text)
            utterance.voice = voice
            utterance.rate = rate
            utterance.postUtteranceDelay = 0.15
            synthesizer.speak(utterance)
        }
    }

    private static func bestEnglishVoice() -> AVSpeechSynthesisVoice? {
        let english = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("en") }
        // Prefer British, then any English; within each, the highest installed quality.
        let ranked = english.sorted {
            if $0.quality.rawValue != $1.quality.rawValue { return $0.quality.rawValue > $1.quality.rawValue }
            return $0.language == "en-GB" && $1.language != "en-GB"
        }
        return ranked.first ?? AVSpeechSynthesisVoice(language: "en-GB")
    }
}

/// Short, distinct physical confirmations. She will learn these as a vocabulary.
@MainActor
enum Haptics {
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private static let notify = UINotificationFeedbackGenerator()
    private static let selection = UISelectionFeedbackGenerator()

    /// Moving focus between items.
    static func tick()    { selection.selectionChanged() }
    /// An item was moved.
    static func move()    { light.impactOccurred(intensity: 0.9) }
    /// Opening a game, submitting an answer.
    static func confirm() { heavy.impactOccurred() }
    /// A gesture that could not be performed (e.g. already first).
    static func blocked() { notify.notificationOccurred(.warning) }
    static func success() { notify.notificationOccurred(.success) }
    static func failure() { notify.notificationOccurred(.error) }
}
