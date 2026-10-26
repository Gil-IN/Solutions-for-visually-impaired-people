# Culture & Mind

An accessible game hub for a highly educated, visually impaired player who uses an iPad with VoiceOver. Five games of history, the arts, literature, music and science, built for maximum contrast, very large type, gestures and audio feedback.

**Games:** Auditory Memory · Connections · The Timeline · Who Am I? · Survival Trivia

## What is in this repository

| Folder | Contents |
|---|---|
| `web/` | The playable web version (`index.html` + `packs/`). All five games, VoiceOver-friendly, with a voice and speed chooser. Runs in Safari and can be added to the iPad home screen. |
| `ios/` | A native SwiftUI iPad app (iPadOS 17+): data layer, speech service, main menu and the complete Timeline game. Needs a Mac with Xcode to build. See `ios/README.md`. |
| `ios/Content/`, `web/packs/` | The question bank as JSON packs: 460 items across 16 disciplines. |
| `content-source/` | The editable source of the question bank. `build_packs.py` regenerates the JSON packs for both versions. |
| `tools/validate_packs.py` | Checks packs for structural errors before they ship. |
| `LLM_GENERATION_PROMPT.md` | Prompts for generating and fact-checking more questions in bulk. |

## Running the web version locally

The page loads its questions with `fetch`, so it must be served rather than opened as a file:

```bash
cd web
python3 -m http.server 8000
# then open http://localhost:8000
```

## Adding questions

1. Add items to the lists in `content-source/*_data.py` (the correct answer always first; it is shuffled automatically).
2. `python3 content-source/build_packs.py`
3. `python3 tools/validate_packs.py web/packs`

New pack files are picked up through `web/packs/manifest.json` (web) and by scanning the bundle (iOS).

## Accessibility principles

- VoiceOver first: every control has a label, value and hint; Timeline events are adjustable, so a one-finger swipe up or down moves them.
- Pure black background, white and yellow text, contrast far above WCAG AAA.
- Large type that also follows the iPad's text-size setting.
- Sound cues and optional spoken narration, with a choice of the device's most natural voices.
- No question repeats until the whole bank for that game has been played.
