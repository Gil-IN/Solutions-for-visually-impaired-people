//
//  QuestionDealer.swift
//  Culture & Mind — Data layer
//
//  Hands out questions so that nothing repeats until the whole bank for a
//  game has been played. History is persisted, so this holds across launches.
//  With 1,000 timeline challenges at 10 per session, that is 100 sessions
//  before the first repeat.
//

import Foundation

actor PlayHistoryStore {

    static let shared = PlayHistoryStore()

    private var played: [String: Set<String>]
    private let fileURL: URL

    init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        fileURL = dir.appendingPathComponent("play_history.json")
        if let data = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode([String: Set<String>].self, from: data) {
            played = decoded
        } else {
            played = [:]
        }
    }

    func playedIDs(for game: GameKind) -> Set<String> { played[game.rawValue] ?? [] }

    func markPlayed(_ id: String, game: GameKind) {
        played[game.rawValue, default: []].insert(id)
        save()
    }

    func resetCycle(for game: GameKind) {
        played[game.rawValue] = []
        save()
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(played) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}

struct QuestionDealer: Sendable {

    var repository: ContentRepository = .shared
    var history: PlayHistoryStore = .shared

    /// Returns `count` items, preferring ones never played, within the difficulty range.
    /// When unplayed items run out, a new cycle starts automatically.
    func deal<Item: GameItem>(
        _ type: Item.Type,
        game: GameKind,
        count: Int,
        difficulty: ClosedRange<Int> = 1...5
    ) async throws -> [Item] {
        let all = try await repository.items(type, for: game)
        let pool = all.filter { difficulty.contains($0.difficulty) }
        let candidates = pool.isEmpty ? all : pool   // never leave her with nothing to play

        let played = await history.playedIDs(for: game)
        var fresh = candidates.filter { !played.contains($0.id) }.shuffled()

        if fresh.count < count {
            // Cycle exhausted: keep the remaining fresh ones first, then start over.
            await history.resetCycle(for: game)
            let freshIDs = Set(fresh.map(\.id))
            fresh += candidates.filter { !freshIDs.contains($0.id) }.shuffled()
        }
        return Array(fresh.prefix(count))
    }

    /// Call when a question has actually been completed, not merely dealt.
    func markPlayed(_ id: String, game: GameKind) async {
        await history.markPlayed(id, game: game)
    }
}
