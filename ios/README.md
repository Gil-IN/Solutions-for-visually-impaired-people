# Culture & Mind — iPad accessibility game hub

SwiftUI · iPadOS 17+ · VoiceOver-first · content-driven by JSON packs.

## 1. Architecture

```
CultureAndMind/
├── App/CultureAndMindApp.swift        @main, RootView (state-switch router), ComingSoonView
├── Data/                              ← no SwiftUI anywhere in this folder
│   ├── Models.swift                   GameKind, Category, GameItem protocol, pack envelope,
│   │                                  LossyArray, and item types for all five games
│   ├── ContentRepository.swift        actor: discovers packs, routes by header, decodes, caches
│   └── QuestionDealer.swift           no-repeat dealing + persisted PlayHistoryStore
├── Services/Narrator.swift            speech (VoiceOver announcement or AVSpeechSynthesizer) + Haptics
├── UI/Theme.swift                     colours, @ScaledMetric fonts, action bar, swipe detection
├── UI/MainMenuView.swift              one-game-per-screen menu
├── Games/Timeline/
│   ├── TimelineGameModel.swift        @Observable game logic + every spoken sentence
│   └── TimelineGameView.swift         gestures, VoiceOver actions, layout
├── Content/*.json                     bundled question packs (one sample per game)
├── Tools/validate_packs.py            validator + merger for LLM-generated batches
└── LLM_GENERATION_PROMPT.md           generator and fact-checker prompts
```

**Layering.** `JSON → ContentRepository → QuestionDealer → GameModel → View`.
Views call intent methods on the model (`select`, `move`, `submit`, `nextRound`)
and read spoken strings from it. Views never touch JSON or the repository.

**How a massive bank loads.**
1. On first request, the repository scans the bundle (root and `Content/`) and
   `Documents/Packs/`. For each file it decodes only `PackHeader` to learn which
   game it belongs to, building an index `GameKind → [URL]`.
2. A game asks for its type, e.g. `TimelineChallenge`. Only that game's files
   are decoded (memory-mapped). Items are wrapped in `LossyArray`, so a
   malformed item is skipped rather than failing the whole file, then
   `isValid` filters structural errors (wrong event count, duplicate dates…).
3. Items are de-duplicated by `id` (a later pack overrides an earlier one —
   use this to correct a bundled item) and cached in memory.
4. `QuestionDealer.deal` filters by difficulty, removes ids already played
   (persisted in Application Support), shuffles, and returns a session. When
   the unplayed pool runs dry it starts a new cycle automatically. Items are
   marked played only on completion.

Ten thousand items is a few megabytes of JSON; decoding is a one-off cost of
well under a second on a modern iPad, off the main thread inside the actor.

**Adding packs without rebuilding.** Add to the target's Info.plist:
`UIFileSharingEnabled = YES` and `LSSupportsOpeningDocumentsInPlace = YES`.
Then drop files into *On My iPad › Culture & Mind › Packs* via the Files app
or Finder. (Call `ContentRepository.shared.invalidate()` if the app is running.)

## 2. Xcode setup

1. New iPad App, SwiftUI, iPadOS 17. Delete the template `ContentView` and `@main`.
2. Drag in `App`, `Data`, `Services`, `UI`, `Games`. Drag in `Content` — either
   as a group or folder reference; the loader searches both locations.
3. Confirm the JSON files are in *Build Phases › Copy Bundle Resources*.
4. Optional: lock orientation to landscape, set *Requires full screen*.
5. Test on device with VoiceOver on (triple-click the top button if set as the
   Accessibility Shortcut), and once with it off.

## 3. Gesture map

| Where | VoiceOver ON | VoiceOver OFF |
|---|---|---|
| Menu | swipe up/down on the card = change game; double-tap = play | swipe up/down = change game; tap = hear; double-tap = play |
| Timeline, event | swipe up = earlier, down = later; rotor *Actions*: move to first/last, hear order, submit | tap = select; swipe up/down = move; swipe left/right = select previous/next |
| Anywhere in a game | two-finger double-tap (Magic Tap) = submit / next; two-finger scrub = menu | yellow bar = submit / next; Menu box = menu |

Why two paths: VoiceOver captures one-finger swipes for its own navigation,
so a raw `DragGesture` never fires while it runs. The VoiceOver path uses
`accessibilityAdjustableAction` (one-finger swipe up/down on a focused
element), which is the native, reliable way to give swipes meaning under VoiceOver.

## 4. JSON structure

Every file is a pack:

```json
{
  "schemaVersion": 1,
  "packId": "timeline-core-001",
  "game": "timeline",                // memory | connections | timeline | who_am_i | trivia
  "title": "The Timeline — Core Pack 1",
  "language": "en",
  "items": [ ... ]
}
```

Fields common to every item: `id` (globally unique, stable — the no-repeat
history depends on it, so never renumber), `category`, `difficulty` (1–5).

**Timeline item**
```json
{
  "id": "tl-music-0001",
  "category": "music",
  "difficulty": 3,
  "prompt": "Four landmark premieres, from the birth of opera to the choral symphony.",
  "events": [
    { "id": "a", "text": "Monteverdi's L'Orfeo is first performed at the Gonzaga court in Mantua",
      "year": 1607, "month": 2, "day": 24, "dateLabel": "February 1607" },
    { "id": "b", "text": "...", "year": 1727, "month": 4, "day": 11, "dateLabel": "April 1727" },
    { "id": "c", "text": "...", "year": 1787, "month": 10, "day": 29, "dateLabel": "October 1787" },
    { "id": "d", "text": "...", "year": 1824, "month": 5, "day": 7, "dateLabel": "May 1824" }
  ],
  "explanation": "Spoken after the reveal."
}
```
- `year` negative for BCE; `month`/`day` optional (`null`) and used to order
  same-year events: sort key = year×10000 + month×100 + day.
- `dateLabel` is what is spoken on reveal ("44 BCE", "May 1824").
- The event `text` must not contain its year.

**Connections** `terms[4]`, `options[4]`, `correctIndex`, `explanation`.
**Who Am I?** `clues[4–8]` hardest first, `options[4]`, `correctIndex`, `explanation`.
**Trivia** `question`, `options[4]`, `correctIndex`, `explanation`, `timeLimitSeconds` (nullable).
**Memory** `theme`, `instructions`, `pairs[3–8]` of `{ "a": {spoken, audioFile}, "b": {...} }`;
`audioFile` names a bundled clip, falling back to speaking `spoken`.

Full examples of each are in `Content/`. When the multiple-choice games are
built they should shuffle options at runtime; the merge tool also shuffles.

## 5. Generating 1,000+ questions

See `LLM_GENERATION_PROMPT.md`, then:

```bash
python3 Tools/validate_packs.py raw/
python3 Tools/validate_packs.py raw/ --merge timeline --out Content/ --pack-size 250
```

## 6. Building the next four games

Copy the Timeline pattern: a `@MainActor @Observable` model that calls
`QuestionDealer().deal(YourItem.self, game: .yourGame, count:)`, exposes intent
methods and spoken strings, and a view that gives every element a label,
value and hint, routes VoiceOver through adjustable / custom / magic-tap /
escape actions, and raw swipes through `SwipeDirection`. Then add the case in
`RootView.gameView(for:)` and set `isPlayable` in `GameKind`.
