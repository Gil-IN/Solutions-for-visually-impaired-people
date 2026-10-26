//
//  MainMenuView.swift
//  Culture & Mind — UI
//
//  One game fills the screen at a time. No list to scan, no small targets.
//
//  VoiceOver OFF                         VoiceOver ON
//  ─────────────────────────────         ─────────────────────────────────
//  Swipe up      → next game             One-finger swipe up   → next game
//  Swipe down    → previous game         One-finger swipe down → previous game
//  Single tap    → hear description      (adjustable element; VoiceOver
//  Double-tap    → play                   reads the new game automatically)
//                                        Double-tap            → play
//

import SwiftUI

struct MainMenuView: View {
    @Binding var selectedIndex: Int
    let onSelect: (GameKind) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var movingForward = true

    private let games = GameKind.allCases
    private var game: GameKind { games[selectedIndex] }

    var body: some View {
        VStack(spacing: 32) {
            Text("Culture & Mind")
                .bodyFont()
                .foregroundStyle(Theme.dimText)
                .accessibilityAddTraits(.isHeader)

            gameCard
                .id(game)   // drives the slide transition
                .transition(cardTransition)

            positionIndicator

            Text("Swipe up or down to browse. Double-tap to play.")
                .bodyFont()
                .foregroundStyle(Theme.dimText)
                .multilineTextAlignment(.center)
                .accessibilityHidden(true)   // the card's hint already says this
        }
        .padding(.horizontal, 48)
        .padding(.vertical, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background)
        .contentShape(Rectangle())
        // Sighted / low-vision gesture layer. When VoiceOver is on it owns
        // one-finger swipes, and the adjustable action below takes over.
        .gesture(DragGesture(minimumDistance: 40).onEnded(handleSwipe))
        .onTapGesture(count: 2) { open() }
        .onTapGesture(count: 1) { speakCurrent() }
        .onAppear {
            Narrator.shared.say(
                "Culture and Mind. \(game.title). Swipe up or down to browse the games. Double-tap to play.",
                delay: 0.5, alsoWithVoiceOver: false)
        }
    }

    // MARK: Card

    private var gameCard: some View {
        VStack(alignment: .leading, spacing: 28) {
            Text(game.title)
                .displayFont()
                .foregroundStyle(Theme.focus)
                .fixedSize(horizontal: false, vertical: true)

            Text(game.spokenDescription)
                .headlineFont()
                .foregroundStyle(Theme.text)
                .fixedSize(horizontal: false, vertical: true)

            if !game.isPlayable {
                Text("In preparation")
                    .bodyFont()
                    .foregroundStyle(Theme.dimText)
            }
        }
        .padding(48)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .overlay(
            RoundedRectangle(cornerRadius: Theme.cornerRadius)
                .strokeBorder(Theme.focus, lineWidth: Theme.focusBorder)
        )
        // One VoiceOver element for the whole card.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Choose a game")
        .accessibilityValue(spokenValue)
        .accessibilityHint("Swipe up or down with one finger to choose another game. Double-tap to play.")
        .accessibilityAddTraits(.isButton)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: step(+1)
            case .decrement: step(-1)
            @unknown default: break
            }
        }
        .accessibilityAction { open() }    // VoiceOver double-tap
    }

    private var spokenValue: String {
        let status = game.isPlayable ? "" : " In preparation."
        return "\(game.title), game \(selectedIndex + 1) of \(games.count). \(game.spokenDescription)\(status)"
    }

    private var positionIndicator: some View {
        HStack(spacing: 20) {
            ForEach(games.indices, id: \.self) { index in
                Capsule()
                    .fill(index == selectedIndex ? Theme.focus : Color(white: 0.45))
                    .frame(width: index == selectedIndex ? 64 : 24, height: 24)
            }
        }
        .accessibilityHidden(true)   // position is in the card's value
    }

    private var cardTransition: AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(
            insertion: .move(edge: movingForward ? .bottom : .top).combined(with: .opacity),
            removal: .move(edge: movingForward ? .top : .bottom).combined(with: .opacity))
    }

    // MARK: Actions

    private func handleSwipe(_ value: DragGesture.Value) {
        switch SwipeDirection(value) {
        case .up:   step(+1)
        case .down: step(-1)
        default:    break
        }
    }

    private func step(_ delta: Int) {
        let target = selectedIndex + delta
        guard games.indices.contains(target) else {
            Haptics.blocked()
            Narrator.shared.say(delta > 0 ? "This is the last game." : "This is the first game.")
            return
        }
        movingForward = delta > 0
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) { selectedIndex = target }
        Haptics.tick()
        // With VoiceOver, the adjustable element re-reads its new value itself.
        let next = games[target]
        Narrator.shared.say("\(next.title). \(next.spokenDescription)", alsoWithVoiceOver: false)
    }

    private func speakCurrent() {
        Narrator.shared.say("\(game.title). \(game.spokenDescription) Double-tap to play.")
    }

    private func open() {
        Haptics.confirm()
        Narrator.shared.stop()
        onSelect(game)
    }
}
