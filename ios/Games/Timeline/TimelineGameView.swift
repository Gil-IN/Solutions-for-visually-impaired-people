//
//  TimelineGameView.swift
//  Culture & Mind — The Timeline
//
//  Four events fill the screen as four enormous rows, earliest at the top.
//
//  VoiceOver ON
//    Swipe right / left      → move between the prompt, the four events, and the action bar
//    On an event: swipe up   → move it one place earlier (VoiceOver says its new position,
//                 swipe down → move it one place later      then the full new order)
//    Rotor "Actions"         → Move to first · Move to last · Hear the full order · Submit
//    Two-finger double-tap   → (Magic Tap) submit, or continue to the next challenge
//    Two-finger scrub (Z)    → return to the menu
//
//  VoiceOver OFF
//    Tap an event            → select it (yellow) and hear it
//    Swipe up / down         → move the selected event earlier / later
//    Swipe left / right      → select the previous / next event
//    Tap the prompt          → hear the challenge and current order again
//    Tap the yellow bar      → submit / next / play again
//

import SwiftUI
import UIKit

struct TimelineGameView: View {
    let onExit: () -> Void

    @State private var model = TimelineGameModel()
    @AccessibilityFocusState private var focusedEventID: String?
    @AccessibilityFocusState private var promptFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 24) {
            topBar
            content
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background.ignoresSafeArea())
        .accessibilityAction(.magicTap) { primaryAction() }
        .accessibilityAction(.escape) { leaveGame() }
        .task { await model.startSession() }
        .onChange(of: model.phase) { _, phase in phaseDidChange(phase) }
    }

    // MARK: Layout

    private var topBar: some View {
        HStack(spacing: 24) {
            Text("Menu")
                .headlineFont()
                .foregroundStyle(Theme.text)
                .frame(width: 220, height: 110)
                .overlay(RoundedRectangle(cornerRadius: Theme.cornerRadius).strokeBorder(Theme.text, lineWidth: 4))
                .contentShape(Rectangle())
                .onTapGesture { leaveGame() }
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel("Return to menu")
                .accessibilityHint("Ends this session. You can also scrub with two fingers anywhere.")

            Spacer()

            if model.phase == .arranging || model.phase == .revealed {
                Text("Challenge \(model.roundNumber) of \(model.challenges.count)   ·   Score \(model.score)")
                    .bodyFont()
                    .foregroundStyle(Theme.dimText)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Progress")
                    .accessibilityValue("Challenge \(model.roundNumber) of \(model.challenges.count). Score \(model.score).")
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            statusScreen(title: "Preparing your challenges…", detail: nil, action: nil)
        case .failed(let message):
            statusScreen(title: "Unable to load questions", detail: message, action: ("Return to menu", leaveGame))
        case .finished:
            statusScreen(title: "Session complete",
                         detail: model.summaryAnnouncement,
                         action: ("Play another session", { Task { await model.startSession() } }))
        case .arranging, .revealed:
            playArea
        }
    }

    private var playArea: some View {
        VStack(spacing: 24) {
            promptHeader
            eventRows
            Text(primaryActionTitle)
                .actionBar()
                .onTapGesture { primaryAction() }
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel(primaryActionTitle)
                .accessibilityHint(model.phase == .arranging
                    ? "Checks your order against history. You can also double-tap with two fingers anywhere."
                    : "Moves on. You can also double-tap with two fingers anywhere.")
        }
    }

    private var promptHeader: some View {
        Text(model.current?.prompt ?? "")
            .headlineFont()
            .foregroundStyle(Theme.focus)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .contentShape(Rectangle())
            .onTapGesture { Narrator.shared.say(model.roundIntroduction) }
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isHeader)
            .accessibilityLabel(model.promptAccessibilityLabel)
            .accessibilityHint("Swipe right to hear the events. On an event, swipe up or down to move it.")
            .accessibilityFocused($promptFocused)
    }

    // MARK: Event rows

    @ViewBuilder
    private var eventRows: some View {
        VStack(spacing: 18) {
            if model.phase == .arranging {
                ForEach(Array(model.order.enumerated()), id: \.element.id) { index, event in
                    arrangingRow(event: event, index: index)
                }
            } else {
                ForEach(model.revealRows) { row in
                    revealRow(row)
                }
            }
        }
        .frame(maxHeight: .infinity)
        .contentShape(Rectangle())
        // Raw swipes for use without VoiceOver (VoiceOver consumes one-finger swipes itself).
        .gesture(DragGesture(minimumDistance: 40).onEnded(handleSwipe))
    }

    private func arrangingRow(event: TimelineEvent, index: Int) -> some View {
        let isSelected = index == model.selectedIndex
        return HStack(spacing: 28) {
            Text("\(index + 1)")
                .displayFont()
                .frame(minWidth: 70)
            Text(event.text)
                .headlineFont()
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(isSelected ? Color.black : Theme.text)
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: Theme.cornerRadius)
                .fill(isSelected ? Theme.focus : Color.black)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.cornerRadius)
                .strokeBorder(isSelected ? Theme.focus : Theme.text, lineWidth: isSelected ? Theme.focusBorder : 3)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            model.select(index)
            Haptics.tick()
            Narrator.shared.say("Selected: \(event.text), \((index + 1).ordinalWord). Swipe up or down to move it.")
        }
        // VoiceOver
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(event.text)
        .accessibilityValue("Position \(index + 1) of \(model.order.count)")
        .accessibilityHint("Swipe up to move earlier, or down to move later.")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: performMove(at: index, by: -1)   // swipe up = earlier = higher on screen
            case .decrement: performMove(at: index, by: +1)
            @unknown default: break
            }
        }
        .accessibilityAction(named: "Move to first") { performMove(at: index, by: -index) }
        .accessibilityAction(named: "Move to last") { performMove(at: index, by: model.order.count - 1 - index) }
        .accessibilityAction(named: "Hear the full order") {
            Narrator.shared.say("Current order: \(model.spokenOrder).")
        }
        .accessibilityAction(named: "Submit order") { primaryAction() }
        .accessibilityFocused($focusedEventID, equals: event.id)
    }

    private func revealRow(_ row: TimelineGameModel.RevealRow) -> some View {
        let tint = row.isCorrect ? Theme.correct : Theme.incorrect
        let verdict = row.isCorrect ? "Correct" : "You placed it \(row.yourPosition.ordinalWord)"
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 24) {
                Text(row.event.dateLabel)
                    .headlineFont()
                    .foregroundStyle(Theme.focus)
                Text(verdict)
                    .bodyFont()
                    .foregroundStyle(tint)
            }
            Text(row.event.text)
                .bodyFont()
                .foregroundStyle(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .overlay(
            RoundedRectangle(cornerRadius: Theme.cornerRadius)
                .strokeBorder(tint, lineWidth: row.isCorrect ? Theme.focusBorder : 4)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(row.correctPosition.ordinalWord.capitalized): \(row.event.dateLabel), \(row.event.text)")
        .accessibilityValue(verdict)
    }

    // MARK: Status screens

    private func statusScreen(title: String, detail: String?, action: (String, () -> Void)?) -> some View {
        VStack(spacing: 40) {
            Spacer()
            Text(title)
                .displayFont()
                .foregroundStyle(Theme.focus)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            if let detail {
                Text(detail)
                    .headlineFont()
                    .foregroundStyle(Theme.text)
                    .multilineTextAlignment(.center)
            }
            Spacer()
            if let action {
                Text(action.0)
                    .actionBar()
                    .onTapGesture { Haptics.confirm(); action.1() }
                    .accessibilityAddTraits(.isButton)
                    .accessibilityLabel(action.0)
            }
        }
    }

    // MARK: Behaviour

    private var primaryActionTitle: String {
        switch model.phase {
        case .arranging: return "Submit order"
        case .revealed:  return model.isLastRound ? "See results" : "Next challenge"
        default:         return ""
        }
    }

    private func primaryAction() {
        switch model.phase {
        case .arranging:
            Haptics.confirm()
            model.submit()
        case .revealed:
            Haptics.tick()
            withAnimation(reduceMotion ? nil : .easeInOut) { model.nextRound() }
        case .finished:
            Task { await model.startSession() }
        default:
            break
        }
    }

    private func performMove(at index: Int, by delta: Int) {
        guard let event = model.order[safe: index] else { return }
        let moved = withAnimation(reduceMotion ? nil : .spring(duration: 0.3)) {
            model.move(at: index, by: delta)
        }
        if moved {
            Haptics.move()
            focusedEventID = event.id   // keep VoiceOver on the item she is carrying
            // VoiceOver first reads the new "Position n of 4"; the full order is queued after it.
            Narrator.shared.say(model.announcementAfterMove(of: event, to: model.selectedIndex),
                                interrupt: !UIAccessibility.isVoiceOverRunning,
                                delay: UIAccessibility.isVoiceOverRunning ? 0.4 : 0)
        } else {
            Haptics.blocked()
            Narrator.shared.say(model.announcementForBlockedMove(at: index, delta: delta))
        }
    }

    private func handleSwipe(_ value: DragGesture.Value) {
        guard model.phase == .arranging, let direction = SwipeDirection(value) else { return }
        switch direction {
        case .up:    performMove(at: model.selectedIndex, by: -1)
        case .down:  performMove(at: model.selectedIndex, by: +1)
        case .left, .right:
            let step = direction == .right ? 1 : -1
            let target = model.selectedIndex + step
            guard model.order.indices.contains(target), let event = model.order[safe: target] else {
                Haptics.blocked()
                Narrator.shared.say(step > 0 ? "That was the last event." : "That was the first event.")
                return
            }
            model.select(target)
            Haptics.tick()
            Narrator.shared.say("\(event.text), \((target + 1).ordinalWord).")
        }
    }

    private func phaseDidChange(_ phase: TimelineGameModel.Phase) {
        switch phase {
        case .arranging:
            // VoiceOver: land on the prompt, which reads itself. Otherwise: speak the full introduction.
            promptFocused = true
            Narrator.shared.say(model.roundIntroduction, delay: 0.5, alsoWithVoiceOver: false)
        case .revealed:
            if model.correctCount == 4 { Haptics.success() } else { Haptics.failure() }
            Narrator.shared.say(model.revealAnnouncement, delay: 0.2)
        case .finished:
            Haptics.success()
            Narrator.shared.say(model.summaryAnnouncement + " Double-tap the bar to play another session.", delay: 0.3)
        case .failed(let message):
            Haptics.failure()
            Narrator.shared.say(message, delay: 0.3)
        case .loading:
            break
        }
    }

    private func leaveGame() {
        Narrator.shared.stop()
        Haptics.confirm()
        onExit()
    }
}
