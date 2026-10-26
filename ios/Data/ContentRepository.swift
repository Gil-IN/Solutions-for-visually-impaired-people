//
//  ContentRepository.swift
//  Culture & Mind — Data layer
//
//  Discovers every question pack, routes each file to its game by reading
//  only the header, decodes lazily, deduplicates by id, and caches.
//
//  Pack locations (all are scanned, later sources win on duplicate ids):
//    1. App bundle — any .json at the bundle root or in a "Content" folder.
//    2. Documents/Packs — new packs dropped in via the Files app or Finder
//       with no rebuild (requires UIFileSharingEnabled + LSSupportsOpeningDocumentsInPlace).
//

import Foundation
import OSLog

actor ContentRepository {

    static let shared = ContentRepository()

    private let log = Logger(subsystem: "CultureAndMind", category: "Content")
    private var packIndex: [GameKind: [URL]]?
    private var cache: [GameKind: Any] = [:]

    enum ContentError: LocalizedError {
        case noContent(GameKind)
        var errorDescription: String? {
            switch self {
            case .noContent(let game):
                return "No questions were found for \(game.title). Please add a question pack."
            }
        }
    }

    // MARK: Public API

    /// All valid, de-duplicated items of a given type for a game.
    func items<Item: GameItem>(_ type: Item.Type, for game: GameKind) throws -> [Item] {
        if let cached = cache[game] as? [Item] { return cached }

        var byID: [String: Item] = [:]
        var rejected = 0

        for url in packURLs(for: game) {
            do {
                let data = try Data(contentsOf: url, options: .mappedIfSafe)
                let pack = try JSONDecoder().decode(QuestionPack<Item>.self, from: data)
                rejected += pack.items.failedCount
                for item in pack.items.elements {
                    if item.isValid { byID[item.id] = item } else { rejected += 1 }
                }
            } catch {
                log.error("Pack \(url.lastPathComponent, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
            }
        }

        let items = Array(byID.values)
        guard !items.isEmpty else { throw ContentError.noContent(game) }
        log.info("\(game.rawValue, privacy: .public): \(items.count) items loaded, \(rejected) rejected")
        cache[game] = items
        return items
    }

    /// Call after new packs are added at runtime.
    func invalidate() {
        packIndex = nil
        cache.removeAll()
    }

    // MARK: Discovery

    private func packURLs(for game: GameKind) -> [URL] {
        if packIndex == nil { packIndex = buildIndex() }
        return packIndex?[game] ?? []
    }

    private func buildIndex() -> [GameKind: [URL]] {
        var index: [GameKind: [URL]] = [:]
        let decoder = JSONDecoder()

        for url in candidateURLs() {
            // Decoding PackHeader ignores the (possibly huge) items array's contents.
            guard let data = try? Data(contentsOf: url, options: .mappedIfSafe),
                  let header = try? decoder.decode(PackHeader.self, from: data),
                  header.schemaVersion == 1
            else { continue }
            index[header.game, default: []].append(url)
        }
        return index
    }

    private func candidateURLs() -> [URL] {
        var urls: [URL] = []
        let bundle = Bundle.main
        urls += bundle.urls(forResourcesWithExtension: "json", subdirectory: nil) ?? []
        urls += bundle.urls(forResourcesWithExtension: "json", subdirectory: "Content") ?? []

        let fm = FileManager.default
        if let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first {
            let packs = docs.appendingPathComponent("Packs", isDirectory: true)
            try? fm.createDirectory(at: packs, withIntermediateDirectories: true)
            let external = (try? fm.contentsOfDirectory(at: packs, includingPropertiesForKeys: nil)) ?? []
            urls += external.filter { $0.pathExtension.lowercased() == "json" }
        }
        // Bundle first, then external (so external packs can correct bundled items).
        var seen = Set<URL>()
        return urls.filter { seen.insert($0.standardizedFileURL).inserted }
    }
}
