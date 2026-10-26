//
//  Models.swift
//  Culture & Mind — Data layer
//
//  Pure value types. No SwiftUI, no UIKit. The UI never sees JSON,
//  and the JSON never needs to know the UI exists.
//

import Foundation

// MARK: - Games

enum GameKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case memory
    case connections
    case timeline
    case whoAmI = "who_am_i"
    case trivia

    var id: String { rawValue }

    var title: String {
        switch self {
        case .memory:      return "Auditory Memory"
        case .connections: return "Connections"
        case .timeline:    return "The Timeline"
        case .whoAmI:      return "Who Am I?"
        case .trivia:      return "Survival Trivia"
        }
    }

    /// Read aloud on the main menu. Written to be heard, not scanned.
    var spokenDescription: String {
        switch self {
        case .memory:
            return "Listen to hidden tiles and pair each concept with its counterpart, such as a composer with a masterpiece."
        case .connections:
            return "Four sophisticated terms share a single hidden thread. Deduce it."
        case .timeline:
            return "Four events from history, art, and science. Arrange them in chronological order."
        case .whoAmI:
            return "Clues about a remarkable figure are revealed one by one. Name them in as few clues as you can."
        case .trivia:
            return "Rapid questions across art, literature, music, and science. Three errors and the round ends."
        }
    }

    /// Games whose interface is built. The data layer already supports all five.
    var isPlayable: Bool { self == .timeline }
}

// MARK: - Categories

/// Unknown categories in future packs decode as `.general` instead of failing.
enum Category: String, Codable, CaseIterable, Sendable {
    case visualArts = "visual_arts"
    case music
    case literature
    case history
    case philosophy
    case science
    case architecture
    case mythology
    case theatre
    case geography
    case mathematics
    case medicine
    case religion
    case linguistics
    case film
    case economics
    case general

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = Category(rawValue: raw) ?? .general
    }

    var spokenName: String {
        switch self {
        case .visualArts:   return "Visual arts"
        case .music:        return "Music"
        case .literature:   return "Literature"
        case .history:      return "History"
        case .philosophy:   return "Philosophy"
        case .science:      return "Science"
        case .architecture: return "Architecture"
        case .mythology:    return "Mythology"
        case .theatre:      return "Theatre"
        case .geography:    return "Geography"
        case .mathematics:  return "Mathematics"
        case .medicine:     return "Medicine"
        case .religion:     return "Religion"
        case .linguistics:  return "Language"
        case .film:         return "Film"
        case .economics:    return "Economics"
        case .general:      return "General culture"
        }
    }
}

// MARK: - Shared protocol for every question type

protocol GameItem: Decodable, Identifiable, Sendable where ID == String {
    /// Globally unique, stable id. Used for the no-repeat history.
    var id: String { get }
    var category: Category { get }
    /// 1 (cultured generalist) … 5 (specialist).
    var difficulty: Int { get }
    /// Structural sanity check. Invalid items are dropped at load time
    /// so one bad entry among thousands never breaks a game.
    var isValid: Bool { get }
}

// MARK: - Pack envelope

/// Read first (cheaply) to route a file to the right game.
struct PackHeader: Decodable, Sendable {
    let schemaVersion: Int
    let packId: String
    let game: GameKind
    let title: String?
}

struct QuestionPack<Item: Decodable>: Decodable {
    let schemaVersion: Int
    let packId: String
    let game: GameKind
    let items: LossyArray<Item>
}

/// Decodes an array, skipping any element that fails to decode.
struct LossyArray<Element: Decodable>: Decodable {
    private(set) var elements: [Element] = []
    private(set) var failedCount = 0

    init(from decoder: Decoder) throws {
        var container = try decoder.unkeyedContainer()
        while !container.isAtEnd {
            if let element = try? container.decode(Element.self) {
                elements.append(element)
            } else {
                // A failed decode does not advance the cursor; consume the element.
                _ = try? container.decode(SkipElement.self)
                failedCount += 1
            }
        }
    }

    private struct SkipElement: Decodable {
        init(from decoder: Decoder) throws {}
    }
}

// MARK: - 1. Auditory Memory

struct MemoryTile: Codable, Hashable, Sendable {
    /// What VoiceOver / the narrator says when the tile is turned.
    let spoken: String
    /// Optional bundled audio clip (e.g. "mahler_lied_excerpt.m4a"). Falls back to `spoken`.
    let audioFile: String?
}

struct MemoryPair: Codable, Hashable, Sendable {
    let a: MemoryTile
    let b: MemoryTile
}

struct MemorySet: GameItem {
    let id: String
    let category: Category
    let difficulty: Int
    let theme: String
    let instructions: String
    let pairs: [MemoryPair]
    let explanation: String?

    var isValid: Bool { (3...8).contains(pairs.count) }
}

// MARK: - 2. Connections

struct ConnectionsPuzzle: GameItem {
    let id: String
    let category: Category
    let difficulty: Int
    let terms: [String]
    let options: [String]
    let correctIndex: Int
    let explanation: String

    var isValid: Bool {
        terms.count == 4 && options.count == 4 && options.indices.contains(correctIndex)
    }
}

// MARK: - 3. The Timeline

struct TimelineEvent: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let text: String
    /// Negative for BCE. There is no year 0.
    let year: Int
    let month: Int?
    let day: Int?
    /// Human, speakable date, e.g. "44 BCE" or "March 1824".
    let dateLabel: String

    /// Sort key with month/day precision for events in the same year.
    var chronologyKey: Int { year * 10_000 + (month ?? 0) * 100 + (day ?? 0) }
}

struct TimelineChallenge: GameItem {
    let id: String
    let category: Category
    let difficulty: Int
    let prompt: String
    let events: [TimelineEvent]
    let explanation: String

    var correctOrder: [TimelineEvent] { events.sorted { $0.chronologyKey < $1.chronologyKey } }

    var isValid: Bool {
        events.count == 4 &&
        Set(events.map(\.chronologyKey)).count == 4 &&
        Set(events.map(\.id)).count == 4
    }
}

// MARK: - 4. Who Am I?

struct WhoAmIPuzzle: GameItem {
    let id: String
    let category: Category
    let difficulty: Int
    /// Ordered from most obscure to most revealing.
    let clues: [String]
    let options: [String]
    let correctIndex: Int
    let explanation: String

    var isValid: Bool {
        (4...8).contains(clues.count) && options.count == 4 && options.indices.contains(correctIndex)
    }
}

// MARK: - 5. Survival Trivia

struct TriviaQuestion: GameItem {
    let id: String
    let category: Category
    let difficulty: Int
    let question: String
    let options: [String]
    let correctIndex: Int
    let explanation: String
    /// Optional per-question override; the game supplies a default.
    let timeLimitSeconds: Int?

    var isValid: Bool { options.count == 4 && options.indices.contains(correctIndex) }
}
