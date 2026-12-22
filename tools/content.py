#!/usr/bin/env python3
"""Kalingo content pipeline.  CSV (what people edit) -> validated JSON (what the app loads).

  python3 tools/content.py build      validate the CSV, write the bundled JSON
  python3 tools/content.py check      validate only; also fail if the JSON is out of date
  python3 tools/content.py bootstrap  create the CSV from the JSON (refuses to overwrite)

Errors stop a build. Warnings never do: they are questions for a native speaker, and are
written to docs/content-review.md. This tool never changes Igbo text.
"""
import csv, difflib, json, re, subprocess, sys, unicodedata
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RES = ROOT / "Kalingo.swiftpm/Resources/Igbo"
JSON_PATH = RES / "offline_lessons.json"
CSV_PATH = ROOT / "content/igbo_phrases.csv"
REPORT = ROOT / "docs/content-review.md"

CATEGORIES = ["greetings", "family", "parents", "everyday_conversations",
              "school", "work", "parties", "traveling_back_home"]
FIELDS = ["display_order", "phrase_id", "phrase_text_id", "language", "category_slug",
          "category_name", "english", "igbo", "storage_key", "word_timestamps", "difficulty",
          "pronunciation_note", "cultural_context", "dialect", "review_note"]
OPTIONAL = ["pronunciation_note", "cultural_context", "dialect", "review_note"]
REQUIRED = [f for f in FIELDS if f not in OPTIONAL]


def fold(s):
    """Lowercase letters only, no tone marks or dots. For comparing, never for display."""
    s = unicodedata.normalize("NFD", s.lower())
    return "".join(c for c in s if c.isalpha())


def duration(path):
    try:
        out = subprocess.run(["afinfo", str(path)], capture_output=True, text=True).stdout
    except FileNotFoundError:   # not on a Mac: skip the duration checks
        return None
    m = re.search(r"estimated duration: ([\d.]+)", out)
    return float(m.group(1)) if m else None


def bootstrap():
    if CSV_PATH.exists():
        sys.exit(f"{CSV_PATH} exists; not overwriting it.")
    rows = json.loads(JSON_PATH.read_text("utf-8"))
    rows.sort(key=lambda r: CATEGORIES.index(r["category_slug"]))  # stable: keeps file order
    with CSV_PATH.open("w", encoding="utf-8", newline="") as f:
        w = csv.DictWriter(f, FIELDS)
        w.writeheader()
        for i, r in enumerate(rows, 1):
            n = len(r["igbo"].split())
            w.writerow({**{k: r.get(k, "") for k in FIELDS}, "display_order": i, "language": "ig",
                        "difficulty": 1 if n <= 2 else 2 if n <= 4 else 3,
                        "word_timestamps": json.dumps(r["word_timestamps"], ensure_ascii=False)})
    print("wrote", CSV_PATH)


def load():
    errors, warnings, out, seen = [], [], [], {}
    with CSV_PATH.open(encoding="utf-8-sig", newline="") as f:
        reader = csv.DictReader(f)
        if missing := set(FIELDS) - set(reader.fieldnames or []):
            sys.exit(f"CSV is missing columns: {sorted(missing)}")
        rows = list(reader)

    for line, r in enumerate(rows, 2):
        where = f"row {line} ({r['english'] or '?'})"
        err = lambda m: errors.append(f"{where}: {m}")
        warn = lambda kind, m: warnings.append((kind, r, m))
        for k in REQUIRED:
            if not (r[k] or "").strip():
                err(f"missing {k}")
        for k in ("phrase_id", "phrase_text_id", "storage_key", "display_order"):
            if r[k] and (k, r[k]) in seen:
                err(f"duplicate {k}, first used on row {seen[k, r[k]]}")
            seen.setdefault((k, r[k]), line)
        for k in FIELDS:
            if r[k] and unicodedata.normalize("NFC", r[k]) != r[k]:
                err(f"{k} is not NFC Unicode, so letters like ọ may not match")
            if "\ufffd" in (r[k] or ""):
                err(f"{k} has a broken character; was the CSV saved as UTF-8?")
        if r["category_slug"] not in CATEGORIES:
            err(f"unknown category {r['category_slug']!r}")

        secs = None
        key = Path(r["storage_key"])
        if key.is_absolute() or ".." in key.parts or "\\" in r["storage_key"]:
            err("storage_key must be a relative path inside Resources/Igbo")
        elif not (RES / key).is_file():
            err(f"recording not found: {key}")
        else:
            secs = duration(RES / key)

        try:
            stamps = json.loads(r["word_timestamps"])
            order, difficulty = int(r["display_order"]), int(r["difficulty"])
            assert difficulty in (1, 2, 3), "difficulty must be 1, 2 or 3"
            assert all({"word", "start", "end"} <= set(s) for s in stamps), "bad timestamp entry"
        except (ValueError, AssertionError, TypeError) as e:
            err(str(e))
            continue

        # Highlighting is only allowed when every displayed word has its own real time span.
        words = r["igbo"].split()
        problems = []
        last = 0.0
        for s in stamps:
            if s["start"] < last - 1e-6 or s["end"] < s["start"]:
                err(f"timestamps run backwards at {s['word']!r}")
            if s["end"] - s["start"] < 0.05:
                problems.append("zero-length words")
            last = s["end"]
        if secs and last > secs + 0.05:
            err(f"timestamps end at {last}s but the recording is {secs:.2f}s")
        if [fold(s["word"]) for s in stamps] != [fold(w) for w in words]:
            problems.append("words differ from the phrase")
        if problems:
            warn("timing", " and ".join(dict.fromkeys(problems)))
        heard = "".join(fold(s["word"]) for s in stamps)
        match = difflib.SequenceMatcher(None, heard, fold(r["igbo"])).ratio()
        if match < 0.5:
            warn("audio", f"transcriber heard “{' '.join(s['word'] for s in stamps)}”")
        if r["review_note"]:
            warn("text", r["review_note"])

        rec = {k: r[k] for k in ("phrase_text_id", "phrase_id", "category_slug", "category_name",
                                 "english", "igbo", "storage_key")}
        rec |= {"word_timestamps": stamps, "language": r["language"], "difficulty": difficulty,
                "display_order": order, "timestamps_reliable": not problems}
        rec |= {k: r[k] for k in ("pronunciation_note", "cultural_context", "dialect") if r[k]}
        out.append(rec)

    by_igbo = {}
    for r in out:
        by_igbo.setdefault(fold(r["igbo"]), []).append(r)
    for g in by_igbo.values():
        if len(g) > 1:
            warnings.append(("text", g[0], "same Igbo as " + ", ".join(f"“{x['english']}”" for x in g[1:])))
    out.sort(key=lambda r: r["display_order"])
    return errors, warnings, out


def report(warnings, total):
    titles = {"text": ("Wording to check", "Spelling, meaning or duplicate questions. Nothing has been changed in the app."),
              "audio": ("Recordings to listen to", "An automatic transcriber heard something far from the text. That can be the transcriber's mistake or the recording's."),
              "timing": ("Word timings that cannot drive highlighting", "The app does not highlight words for these phrases.")}
    lines = ["# Content for native-speaker review", "",
             f"Generated by `tools/content.py` from {total} phrases. Do not edit by hand.", ""]
    for kind, (title, blurb) in titles.items():
        rows = [(r, m) for k, r, m in warnings if k == kind]
        lines += [f"## {title} ({len(rows)})", "", blurb, "", "| English | Igbo in app | Question |", "|---|---|---|"]
        lines += [f"| {r['english']} | {r['igbo']} | {m} |" for r, m in rows] + [""]
    return "\n".join(lines)


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else "build"
    if cmd == "bootstrap":
        return bootstrap()
    errors, warnings, out = load()
    for e in errors:
        print("ERROR", e)
    if errors:
        sys.exit(f"{len(errors)} error(s); nothing written.")
    text = json.dumps(out, ensure_ascii=False, indent=1) + "\n"
    count = {k: sum(1 for w in warnings if w[0] == k) for k in ("text", "audio", "timing")}
    print(f"{len(out)} phrases valid. For review: {count}")
    if cmd == "check":
        if JSON_PATH.read_text("utf-8") != text:
            sys.exit("offline_lessons.json is out of date; run: python3 tools/content.py build")
    elif cmd == "build":
        JSON_PATH.write_text(text, "utf-8")
        REPORT.write_text(report(warnings, len(out)), "utf-8")
        print("wrote", JSON_PATH.relative_to(ROOT), "and", REPORT.relative_to(ROOT))
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
