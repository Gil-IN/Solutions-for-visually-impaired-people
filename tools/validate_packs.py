#!/usr/bin/env python3
"""
Culture & Mind — question pack validator and merger.

Checks every pack against the same rules the app enforces at load time
(the app silently drops invalid items; this tells you which ones and why),
plus editorial checks the app cannot make.

Usage
  python3 validate_packs.py Content/                 # validate every .json in a folder
  python3 validate_packs.py batch1.json batch2.json  # validate specific files
  python3 validate_packs.py raw/ --merge timeline --out Content/ --pack-size 250
        # merge many LLM batches of one game into clean, de-duplicated packs,
        # dropping invalid items and shuffling option order.

Accepted input: a full pack object, or a bare JSON array of items (as an LLM
often returns). Exit status is 1 if any errors were found.
"""
import argparse, json, random, re, sys
from pathlib import Path

GAMES = {"memory", "connections", "timeline", "who_am_i", "trivia"}
CATEGORIES = {"visual_arts", "music", "literature", "history", "philosophy",
              "science", "architecture", "mythology", "theatre", "general",
              "geography", "mathematics", "medicine", "religion", "linguistics", "film", "economics"}
ID_RE = re.compile(r"^[a-z]{2}-[a-z_]+-\d{4,}$")
FOUR_OPTION_GAMES = {"connections", "who_am_i", "trivia"}


def key(e):
    return e["year"] * 10000 + (e.get("month") or 0) * 100 + (e.get("day") or 0)


def check_item(game, it):
    errs = []
    req = lambda *f: [errs.append(f"missing '{x}'") for x in f if x not in it]
    req("id", "category", "difficulty")
    if errs:
        return errs
    if not ID_RE.match(str(it["id"])):
        errs.append(f"id '{it['id']}' should look like 'tl-music-0001'")
    if it["category"] not in CATEGORIES:
        errs.append(f"unknown category '{it['category']}' (would become 'general')")
    if not isinstance(it["difficulty"], int) or not 1 <= it["difficulty"] <= 5:
        errs.append("difficulty must be an integer 1–5")

    if game in FOUR_OPTION_GAMES:
        opts = it.get("options", [])
        if len(opts) != 4:
            errs.append("needs exactly 4 options")
        elif len({o.strip().lower() for o in opts}) != 4:
            errs.append("options are not distinct")
        if not isinstance(it.get("correctIndex"), int) or not 0 <= it.get("correctIndex", -1) < 4:
            errs.append("correctIndex must be 0–3")
        if not it.get("explanation"):
            errs.append("missing explanation")

    if game == "timeline":
        req("prompt", "events", "explanation")
        ev = it.get("events", [])
        if len(ev) != 4:
            errs.append("needs exactly 4 events")
        else:
            try:
                if len({key(e) for e in ev}) != 4:
                    errs.append("two events share the same date key — add month/day")
                for e in ev:
                    for f in ("id", "text", "year", "dateLabel"):
                        if f not in e:
                            errs.append(f"event missing '{f}'")
                    if e.get("year") == 0:
                        errs.append("year 0 does not exist")
                    if isinstance(e.get("year"), int) and e["year"] < 0 and "BCE" not in e.get("dateLabel", ""):
                        errs.append(f"negative year {e['year']} but dateLabel lacks 'BCE'")
                    if str(abs(e.get("year", 0))) in e.get("text", ""):
                        errs.append(f"event text gives away its own year: '{e['text']}'")
                if len({e.get("id") for e in ev}) != 4:
                    errs.append("event ids must be distinct")
            except (TypeError, KeyError) as x:
                errs.append(f"malformed event: {x}")
    elif game == "connections":
        if len(it.get("terms", [])) != 4:
            errs.append("needs exactly 4 terms")
    elif game == "who_am_i":
        n = len(it.get("clues", []))
        if not 4 <= n <= 8:
            errs.append("needs 4–8 clues")
        ans = (it.get("options") or [""] * 4)[it.get("correctIndex", 0) if isinstance(it.get("correctIndex"), int) and 0 <= it.get("correctIndex") < 4 else 0]
        surname = ans.split()[-1].lower() if ans else ""
        if surname and any(re.search(r"\b" + re.escape(surname) + r"\b", c.lower()) for c in it.get("clues", [])[:-1]):
            errs.append(f"an early clue names the answer ('{surname}')")
    elif game == "trivia":
        req("question")
    elif game == "memory":
        req("theme", "instructions", "pairs")
        p = it.get("pairs", [])
        if not 3 <= len(p) <= 8:
            errs.append("needs 3–8 pairs")
        if any("spoken" not in x.get("a", {}) or "spoken" not in x.get("b", {}) for x in p):
            errs.append("each pair needs a.spoken and b.spoken")
    return errs


def load(path):
    data = json.loads(Path(path).read_text(encoding="utf-8"))
    if isinstance(data, list):
        return None, data
    return data, data.get("items", [])


def infer_game(header, items):
    if header and header.get("game") in GAMES:
        return header["game"]
    first = items[0] if items else {}
    prefix = str(first.get("id", ""))[:2]
    return {"tl": "timeline", "cx": "connections", "wa": "who_am_i", "tr": "trivia", "mm": "memory"}.get(prefix)


def shuffle_options(it):
    opts = it["options"]
    correct = opts[it["correctIndex"]]
    random.shuffle(opts)
    it["correctIndex"] = opts.index(correct)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("paths", nargs="+")
    ap.add_argument("--merge", choices=sorted(GAMES))
    ap.add_argument("--out", default=".")
    ap.add_argument("--pack-size", type=int, default=250)
    a = ap.parse_args()

    files = []
    for p in map(Path, a.paths):
        files += [f for f in sorted(p.glob("*.json")) if f.name != "manifest.json"] if p.is_dir() else [p]

    seen, total_err, good = {}, 0, {}
    for f in files:
        try:
            header, items = load(f)
        except json.JSONDecodeError as x:
            print(f"✗ {f}: not valid JSON ({x})"); total_err += 1; continue
        game = infer_game(header, items)
        if game is None:
            print(f"✗ {f}: cannot tell which game this is"); total_err += 1; continue
        if header and header.get("schemaVersion") != 1:
            print(f"✗ {f}: schemaVersion must be 1"); total_err += 1
        bad = 0
        for it in items:
            errs = check_item(game, it)
            iid = it.get("id", "?")
            if iid in seen:
                errs.append(f"duplicate id (also in {seen[iid]})")
            seen.setdefault(iid, f.name)
            if errs:
                bad += 1; total_err += len(errs)
                print(f"  ✗ {f.name} › {iid}: " + "; ".join(errs))
            else:
                good.setdefault(game, []).append(it)
        print(f"{'✓' if bad == 0 else '!'} {f.name}: {game}, {len(items) - bad}/{len(items)} valid")

    if a.merge:
        items = good.get(a.merge, [])
        for it in items:
            if "options" in it:
                shuffle_options(it)
        out = Path(a.out); out.mkdir(parents=True, exist_ok=True)
        prefix = a.merge.replace("_", "-")
        for n, start in enumerate(range(0, len(items), a.pack_size), 1):
            chunk = items[start:start + a.pack_size]
            pack = {"schemaVersion": 1, "packId": f"{prefix}-generated-{n:03d}", "game": a.merge,
                    "title": f"{a.merge} generated pack {n}", "language": "en", "items": chunk}
            name = out / f"{a.merge}_generated_{n:03d}.json"
            name.write_text(json.dumps(pack, ensure_ascii=False, indent=2), encoding="utf-8")
            print(f"→ wrote {name} ({len(chunk)} items)")

    print(f"\n{len(seen)} unique ids, {total_err} problem(s).")
    sys.exit(1 if total_err else 0)


if __name__ == "__main__":
    main()
