#!/usr/bin/env python3
"""Localization extractor (redesign-plan Т-12).

Collects every Russian player-facing string of the game into
assets/l10n/strings.csv with the columns key, ru, en, context:

* data json (assets/data/*.json): every string value holding Cyrillic, except
  "_"-prefixed keys (designer notes) and files / keys in SKIP_*. A dict with a
  "text" key and a "ru" key (dialogue.json, scenes.json) is keyed by its text
  key (DLG_..., GOD_PERUN_10); other values by "<file>:<path>", the path using
  a row's "id" when it has one.
* GDScript string literals in src/**/*.gd holding Cyrillic, outside comments,
  doc comments and log / assert calls (key "gd:<md5 of the text>").

One row per distinct Russian text (the first key wins, the context lists up to
four places). Re-running keeps existing translations: by key first, then by the
Russian text. When a keyed row's Russian changed, the translation is kept but
its context is marked "STALE" so validate.py reports it for review.

Usage: python3 tools/l10n/extract.py [--root .] [--lint]
--lint  also prints Cyrillic literals of src/ui and src/base that are not
        inside Loc.t(...) and not on a draw/text line (Т-12 literal linter).
"""
import argparse
import csv
import hashlib
import json
import os
import re
import sys

CYR = re.compile("[Ѐ-ӿ]")
SKIP_FILES = {"audio.json", "bestiary_draft.json", "room_templates_forest.json",
              "room_templates_frost.json", "room_templates_swamp.json",
              "room_templates_swamp_draft.json"}
SKIP_KEYS = {"notes", "note", "comment"}
# "_"-prefixed blocks that are player data, not notes: path -> the children walked.
# enemies.json _lore.boss_rules (CD-5 «Чем светить», was boss_weak.json) and
# _lore.families / marks (family and law names, habits and tales in the codex).
KEEP_UNDERSCORE = {"_lore": {"boss_rules", "families", "marks"}}
SKIP_GD_DIRS = ("src/debug/",)
LOG_CALL = re.compile(r"\b(push_warning|push_error|printerr|print|prints|assert)\s*\(")
HEADER = ["key", "ru", "en", "context"]


def walk_json(fname, node, path, out):
    """Appends (key, ru, context) for every Cyrillic string under node."""
    if isinstance(node, dict):
        if isinstance(node.get("text"), str) and isinstance(node.get("ru"), str) \
                and not CYR.search(node["text"]) and CYR.search(node["ru"]):
            out.append((node["text"], node["ru"], "%s:%s" % (fname, path)))
        only = KEEP_UNDERSCORE.get(path.rsplit("/", 1)[-1]) if path else None
        for k, v in node.items():
            if only is not None and k not in only:
                continue
            if (k.startswith("_") and k not in KEEP_UNDERSCORE) or k in SKIP_KEYS:
                continue
            if k == "ru" and isinstance(node.get("text"), str) and not CYR.search(node["text"]):
                continue
            walk_json(fname, v, "%s/%s" % (path, k) if path else k, out)
    elif isinstance(node, list):
        for i, v in enumerate(node):
            tag = v.get("id") if isinstance(v, dict) and isinstance(v.get("id"), str) else str(i)
            walk_json(fname, v, "%s[%s]" % (path, tag), out)
    elif isinstance(node, str) and CYR.search(node):
        out.append(("%s:%s" % (fname, path), node, "%s:%s" % (fname, path)))


def gd_literals(text):
    """Yields (line_no, literal, line) for double-quoted literals outside comments."""
    for no, line in enumerate(text.split("\n"), 1):
        i = 0
        n = len(line)
        while i < n:
            ch = line[i]
            if ch == "#":
                break
            if ch in "\"'":
                q = ch
                j = i + 1
                buf = []
                while j < n and line[j] != q:
                    if line[j] == "\\" and j + 1 < n:
                        nxt = line[j + 1]
                        buf.append({"n": "\n", "t": "\t", '"': '"', "'": "'", "\\": "\\"}.get(nxt, "\\" + nxt))
                        j += 2
                        continue
                    buf.append(line[j])
                    j += 1
                if q == '"':
                    yield no, "".join(buf), line
                i = j + 1
                continue
            i += 1


def collect(root):
    """All (key, ru, context) of the data json and the GDScript sources."""
    out = []
    ddir = os.path.join(root, "assets", "data")
    for f in sorted(os.listdir(ddir)):
        if not f.endswith(".json") or f in SKIP_FILES:
            continue
        with open(os.path.join(ddir, f), encoding="utf-8") as fh:
            walk_json(f, json.load(fh), "", out)
    # LD-7: the full map names the landmark rooms; the other template names
    # stay designer-facing, so only flagged templates are collected.
    for f in sorted(os.listdir(ddir)):
        if not (f.startswith("room_templates_") and f.endswith(".json") and "draft" not in f):
            continue
        with open(os.path.join(ddir, f), encoding="utf-8") as fh:
            for t in json.load(fh).get("templates", []):
                if t.get("landmark") and CYR.search(t.get("name", "")):
                    key = "%s:templates[%s]/name" % (f, t["id"])
                    out.append((key, t["name"], key))
    sdir = os.path.join(root, "src")
    for dp, _dn, fns in sorted(os.walk(sdir)):
        for fn in sorted(fns):
            if not fn.endswith(".gd"):
                continue
            p = os.path.join(dp, fn)
            rel = os.path.relpath(p, root).replace(os.sep, "/")
            if rel.startswith(SKIP_GD_DIRS) or rel == "src/core/loc.gd":
                continue
            with open(p, encoding="utf-8") as fh:
                src = fh.read()
            for no, lit, line in gd_literals(src):
                if not CYR.search(lit) or LOG_CALL.search(line):
                    continue
                key = "gd:" + hashlib.md5(lit.encode("utf-8")).hexdigest()[:10]
                out.append((key, lit, "%s:%d" % (rel, no)))
    return out


def read_csv(path):
    if not os.path.exists(path):
        return []
    with open(path, encoding="utf-8", newline="") as fh:
        return [dict(r) for r in csv.DictReader(fh)]


def merge(found, old_rows):
    """One row per distinct ru; keeps old translations (by key, then by ru)."""
    by_key = {r["key"]: r for r in old_rows}
    by_ru = {}
    for r in old_rows:
        if r.get("en"):
            by_ru.setdefault(r["ru"], r["en"])
    rows = {}
    order = []
    for key, ru, ctx in found:
        if ru in rows:
            c = rows[ru]["_ctx"]
            if len(c) < 4 and ctx not in c:
                c.append(ctx)
            continue
        en = ""
        stale = False
        old = by_key.get(key)
        if old is not None and old.get("en"):
            en = old["en"]
            stale = old["ru"] != ru
        if (not en or stale) and ru in by_ru:
            en = by_ru[ru]
            stale = False
        rows[ru] = {"key": key, "ru": ru, "en": en, "_ctx": [ctx], "_stale": stale}
        order.append(ru)
    out = []
    for ru in order:
        r = rows[ru]
        ctx = " | ".join(r["_ctx"])
        if r["_stale"]:
            ctx = "STALE " + ctx
        out.append({"key": r["key"], "ru": r["ru"], "en": r["en"], "context": ctx})
    return out


def write_csv(path, rows):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8", newline="") as fh:
        w = csv.DictWriter(fh, fieldnames=HEADER, quoting=csv.QUOTE_ALL, lineterminator="\n")
        w.writeheader()
        for r in rows:
            w.writerow({k: r[k].replace("\n", "\\n") if isinstance(r[k], str) else r[k] for k in HEADER})


def lint(root):
    """Cyrillic literals in UI code that never reach Loc.t (best effort)."""
    hits = 0
    for sub in ("src/ui", "src/base"):
        for dp, _dn, fns in os.walk(os.path.join(root, sub)):
            for fn in sorted(fns):
                if not fn.endswith(".gd"):
                    continue
                p = os.path.join(dp, fn)
                with open(p, encoding="utf-8") as fh:
                    for no, lit, line in gd_literals(fh.read()):
                        if CYR.search(lit) and "Loc.t(" not in line and "draw_" not in line \
                                and ".text =" not in line and not LOG_CALL.search(line):
                            hits += 1
                            print("lint: %s:%d %s" % (os.path.relpath(p, root), no, lit[:60]))
    print("lint: %d literal(s) outside Loc.t / draw / .text lines" % hits)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--root", default=".")
    ap.add_argument("--lint", action="store_true")
    a = ap.parse_args()
    path = os.path.join(a.root, "assets", "l10n", "strings.csv")
    rows = merge(collect(a.root), read_csv(path))
    write_csv(path, rows)
    done = sum(1 for r in rows if r["en"])
    print("extract: %d strings, %d translated (%.1f%%) -> %s" % (len(rows), done, 100.0 * done / max(1, len(rows)), path))
    if a.lint:
        lint(a.root)
    return 0


if __name__ == "__main__":
    sys.exit(main())
