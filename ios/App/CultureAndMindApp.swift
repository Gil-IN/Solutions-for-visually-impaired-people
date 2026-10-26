//
//  CultureAndMindApp.swift
//  Culture & Mind
//
//  Deployment target: iPadOS 17+.
//  Navigation is a simple state switch rather than a NavigationStack:
//  no small back chevrons, no edge-swipe ambiguities, and VoiceOver focus
//  lands predictably at the top of every new screen.
//

import SwiftUI

@main
struct CultureAndMindApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.dark)
                .statusBarHidden(true)
                .persistentSystemOverlays(.hidden)
        }
    }
}

enum Route: Equatable {
    case menu
    case game(GameKind)
}

struct RootView: View {
    @State private var route: Route = .menu
    @State private var lastMenuIndex = 0

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            switch route {
            case .menu:
                MainMenuView(selectedIndex: $lastMenuIndex) { game in
                    route = .game(game)
                }
            case .game(let game):
                gameView(for: game) { route = .menu }
            }
        }
        .onChange(of: route) {
            // Tell VoiceOver the whole screen changed so it re-reads from the top.
            AccessibilityNotification.ScreenChanged().post()
        }
    }

    @ViewBuilder
    private func gameView(for game: GameKind, exit: @escaping () -> Void) -> some View {
        switch game {
        case .timeline:
            TimelineGameView(onExit: exit)
        default:
            ComingSoonView(game: game, onExit: exit)
        }
    }
}

/// Placeholder for games whose data layer exists but whose UI is not yet built.
struct ComingSoonView: View {
    let game: GameKind
    let onExit: () -> Void

    var body: some View {
        VStack(spacing: 40) {
            Spacer()
            Text(game.title)
                .displayFont()
                .foregroundStyle(Theme.focus)
                .accessibilityAddTraits(.isHeader)
            Text("This game is being prepared. Its questions are already supported by the content library.")
                .headlineFont()
                .foregroundStyle(Theme.text)
                .multilineTextAlignment(.center)
            Spacer()
            Text("Return to menu")
                .actionBar()
                .onTapGesture { Haptics.confirm(); onExit() }
                .accessibilityAddTraits(.isButton)
                .accessibilityHint("Double-tap to go back to the list of games.")
        }
        .padding(40)
        .accessibilityAction(.escape) { onExit() }
        .onAppear { Narrator.shared.say("\(game.title). This game is being prepared.", delay: 0.6, alsoWithVoiceOver: false) }
    }
}
