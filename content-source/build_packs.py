"""Builds the second core pack for each game from the source data files,
shuffles answer positions, writes packs + manifest for the web app and the
Swift project, then the validator is run separately."""
import json, random, sys
from collections import defaultdict
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from trivia_data import T
from connections_data import C
from timeline_data import L
from whoami_memory_data import W, M

random.seed(20261026)
PREFIX = {"trivia": "tr", "connections": "cx", "timeline": "tl", "who_am_i": "wa", "memory": "mm"}
counters = defaultdict(lambda: 1000)

def new_id(game, cat):
    counters[(game, cat)] += 1
    return f"{PREFIX[game]}-{cat}-{counters[(game, cat)]:04d}"

def options(opts):
    correct = opts[0]
    o = opts[:]
    random.shuffle(o)
    return o, o.index(correct)

def pack(game, items):
    return {"schemaVersion": 1, "packId": f"{game.replace('_','-')}-core-002", "game": game,
            "title": f"Core Pack 2", "language": "en", "items": items}

out = {}
items = []
for cat, d, q, opts, ex in T:
    o, ci = options(opts)
    items.append({"id": new_id("trivia", cat), "category": cat, "difficulty": d, "question": q,
                  "options": o, "correctIndex": ci, "explanation": ex, "timeLimitSeconds": None})
out["trivia"] = items

items = []
for cat, d, terms, opts, ex in C:
    o, ci = options(opts)
    t = terms[:]; random.shuffle(t)
    items.append({"id": new_id("connections", cat), "category": cat, "difficulty": d, "terms": t,
                  "options": o, "correctIndex": ci, "explanation": ex})
out["connections"] = items

items = []
for cat, d, prompt, evs, ex in L:
    events = [{"text": t, "year": y, "month": m, "day": dd, "dateLabel": lab} for t, y, m, dd, lab in evs]
    keys = [e["year"] * 10000 + (e["month"] or 0) * 100 + (e["day"] or 0) for e in events]
    assert keys == sorted(keys), f"source order not chronological: {prompt}"
    random.shuffle(events)
    for letter, e in zip("abcd", events):
        e["id"] = letter
    events = [{"id": e["id"], **{k: e[k] for k in ("text", "year", "month", "day", "dateLabel")}} for e in events]
    items.append({"id": new_id("timeline", cat), "category": cat, "difficulty": d, "prompt": prompt,
                  "events": events, "explanation": ex})
out["timeline"] = items

items = []
for cat, d, clues, opts, ex in W:
    o, ci = options(opts)
    items.append({"id": new_id("who_am_i", cat), "category": cat, "difficulty": d, "clues": clues,
                  "options": o, "correctIndex": ci, "explanation": ex})
out["who_am_i"] = items

items = []
for cat, d, theme, instr, pairs in M:
    items.append({"id": new_id("memory", cat), "category": cat, "difficulty": d, "theme": theme,
                  "instructions": instr,
                  "pairs": [{"a": {"spoken": a, "audioFile": None}, "b": {"spoken": b, "audioFile": None}} for a, b in pairs],
                  "explanation": None})
out["memory"] = items

ROOT = Path(__file__).resolve().parent.parent
targets = [ROOT / "web" / "packs", ROOT / "ios" / "Content"]
for game, its in out.items():
    for t in targets:
        (t / f"{game}_core_002.json").write_text(json.dumps(pack(game, its), ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"{game}: {len(its)}")

web = targets[0]
packs = []
for f in sorted(web.glob("*.json")):
    if f.name == "manifest.json":
        continue
    packs.append({"file": f.name, "game": json.loads(f.read_text())["game"]})
(web / "manifest.json").write_text(json.dumps({"schemaVersion": 1, "packs": packs}, indent=2))
print("manifest:", len(packs), "packs")
