//
//  TimelineGameModel.swift
//  Culture & Mind — The Timeline
//
//  Game logic only. Knows nothing about views or gestures; it exposes
//  intent methods (select, move, submit, next) and the sentences that
//  should be spoken. Every UI path — VoiceOver adjustable actions, custom
//  actions, raw swipes, taps — funnels into these same methods.
//

import Foundation
import Observation

@MainActor
@Observable
final class TimelineGameModel {

    enum Phase: Equatable {
        case loading
        case arranging
        case revealed
        case finished
        case failed(String)
    }

    struct RevealRow: Identifiable {
        let event: TimelineEvent
        let correctPosition: Int     // 1-based
        let yourPosition: Int        // 1-based
        var isCorrect: Bool { correctPosition == yourPosition }
        var id: String { event.id }
    }

    // MARK: State

    private(set) var phase: Phase = .loading
    private(set) var challenges: [TimelineChallenge] = []
    private(set) var roundIndex = 0
    private(set) var order: [TimelineEvent] = []
    private(set) var selectedIndex = 0
    private(set) var revealRows: [RevealRow] = []
    private(set) var score = 0
    private(set) var perfectRounds = 0

    let roundsPerSession: Int
    let difficulty: ClosedRange<Int>
    private let dealer: QuestionDealer

    static let pointsPerPosition = 1
    static let perfectBonus = 2
    static var maxPointsPerRound: Int { 4 * pointsPerPosition + perfectBonus }

    init(roundsPerSession: Int = 10, difficulty: ClosedRange<Int> = 2...5, dealer: QuestionDealer = QuestionDealer()) {
        self.roundsPerSession = roundsPerSession
        self.difficulty = difficulty
        self.dealer = dealer
    }

    var current: TimelineChallenge? { challenges[safe: roundIndex] }
    var roundNumber: Int { roundIndex + 1 }
    var isLastRound: Bool { roundIndex >= challenges.count - 1 }
    var selectedEvent: TimelineEvent? { order[safe: selectedIndex] }

    // MARK: Session

    func startSession() async {
        phase = .loading
        score = 0
        perfectRounds = 0
        roundIndex = 0
        do {
            challenges = try await dealer.deal(
                TimelineChallenge.self, game: .timeline,
                count: roundsPerSession, difficulty: difficulty)
            beginRound()
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    private func beginRound() {
        guard let challenge = current else { phase = .finished; return }
        let correctIDs = challenge.correctOrder.map(\.id)
        var shuffled = challenge.events.shuffled()
        // Never deal an already-solved order.
        while shuffled.map(\.id) == correctIDs { shuffled.shuffle() }
        order = shuffled
        selectedIndex = 0
        revealRows = []
        phase = .arranging
    }

    func nextRound() {
        guard phase == .revealed else { return }
        if isLastRound {
            phase = .finished
        } else {
            roundIndex += 1
            beginRound()
        }
    }

    // MARK: Arranging

    func select(_ index: Int) {
        guard phase == .arranging, order.indices.contains(index) else { return }
        selectedIndex = index
    }

    /// Moves the event at `index`. Negative delta = earlier (up). Returns false if blocked.
    @discardableResult
    func move(at index: Int, by delta: Int) -> Bool {
        guard phase == .arranging, order.indices.contains(index) else { return false }
        let target = min(max(index + delta, 0), order.count - 1)
        guard target != index else { return false }
        let event = order.remove(at: index)
        order.insert(event, at: target)
        selectedIndex = target
        return true
    }

    @discardableResult
    func moveSelected(by delta: Int) -> Bool { move(at: selectedIndex, by: delta) }

    func submit() {
        guard phase == .arranging, let challenge = current else { return }
        let correct = challenge.correctOrder
        revealRows = correct.enumerated().map { position, event in
            let yours = (order.firstIndex(of: event) ?? 0) + 1
            return RevealRow(event: event, correctPosition: position + 1, yourPosition: yours)
        }
        let hits = revealRows.filter(\.isCorrect).count
        score += hits * Self.pointsPerPosition
        if hits == 4 {
            score += Self.perfectBonus
            perfectRounds += 1
        }
        phase = .revealed
        Task { await dealer.markPlayed(challenge.id, game: .timeline) }
    }

    var correctCount: Int { revealRows.filter(\.isCorrect).count }

    // MARK: Spoken text (all wording lives here, not in the view)

    var roundIntroduction: String {
        guard let c = current else { return "" }
        return "Challenge \(roundNumber) of \(challenges.count). \(c.category.spokenName). \(c.prompt) " +
               "Arrange from earliest to latest. The current order is: \(spokenOrder)."
    }

    var promptAccessibilityLabel: String {
        guard let c = current else { return "" }
        return "Challenge \(roundNumber) of \(challenges.count). \(c.category.spokenName). \(c.prompt) Arrange from earliest, at the top, to latest, at the bottom."
    }

    var spokenOrder: String {
        order.enumerated()
            .map { "\(($0.offset + 1).ordinalWord), \($0.element.text)" }
            .joined(separator: "; ")
    }

    func announcementAfterMove(of event: TimelineEvent, to index: Int) -> String {
        "\(event.text), now \((index + 1).ordinalWord). New order: \(spokenOrder)."
    }

    func announcementForBlockedMove(at index: Int, delta: Int) -> String {
        guard let event = order[safe: index] else { return "" }
        return delta < 0 ? "\(event.text) is already first." : "\(event.text) is already last."
    }

    var revealAnnouncement: String {
        guard let c = current else { return "" }
        let verdict: String
        switch correctCount {
        case 4: verdict = "Perfect chronology. Six points."
        case 0: verdict = "None in the right place."
        case 1: verdict = "One event in the right place."
        default: verdict = "\(correctCount) of 4 in the right place."
        }
        let truth = revealRows
            .map { "\($0.event.dateLabel), \($0.event.text)" }
            .joined(separator: "; ")
        return "\(verdict) The true order: \(truth). \(c.explanation)"
    }

    var summaryAnnouncement: String {
        let max = challenges.count * Self.maxPointsPerRound
        let perfect = perfectRounds == 1 ? "one perfect round" : "\(perfectRounds) perfect rounds"
        return "Session complete. You scored \(score) of a possible \(max), with \(perfect)."
    }
}
