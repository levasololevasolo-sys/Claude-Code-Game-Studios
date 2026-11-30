## Validator of the localization table (redesign-plan Т-12): rows without a
## translation, placeholders that differ between ru and the translation (a
## "%d" lost in English would break Loc's template fill), rows marked STALE by
## tools/l10n/extract.py, and keys the game asks for that the table lacks.
## Pure static functions over rows as Loc.read_csv returns them, so gdUnit
## drives them without files; tools/l10n/validate.py runs the same rules in CI.
class_name LocCheck
extends RefCounted

## Keys of rows whose `lang` column is empty.
static func missing(rows: Array, lang: String = "en") -> PackedStringArray:
	var out := PackedStringArray()
	var c := _cols(rows, lang)
	if c.is_empty():
		return out
	for i in range(1, rows.size()):
		var r: PackedStringArray = rows[i]
		if r.size() <= int(c.tr) or String(r[c.tr]) == "":
			out.append(String(r[c.key]) if r.size() > int(c.key) else "")
	return out

## Keys of translated rows whose placeholders (%d, %s, %.1f, {name}, in order)
## differ from the Russian.
static func bad_placeholders(rows: Array, lang: String = "en") -> PackedStringArray:
	var out := PackedStringArray()
	var c := _cols(rows, lang)
	if c.is_empty() or int(c.ru) < 0:
		return out
	for i in range(1, rows.size()):
		var r: PackedStringArray = rows[i]
		if r.size() <= maxi(int(c.tr), int(c.ru)) or String(r[c.tr]) == "":
			continue
		if specs(String(r[c.ru])) != specs(String(r[c.tr])):
			out.append(String(r[c.key]))
	return out

## Keys of rows whose context starts with "STALE" (the Russian changed after
## the translation was made).
static func stale(rows: Array) -> PackedStringArray:
	var out := PackedStringArray()
	var c := _cols(rows, "context")
	if c.is_empty():
		return out
	for i in range(1, rows.size()):
		var r: PackedStringArray = rows[i]
		if r.size() > int(c.tr) and String(r[c.tr]).begins_with("STALE"):
			out.append(String(r[c.key]))
	return out

## Of `wanted` (text keys the data refers to), the ones with no row at all.
static func unknown_keys(rows: Array, wanted: Array) -> PackedStringArray:
	var have := {}
	var c := _cols(rows, "key")
	if not c.is_empty():
		for i in range(1, rows.size()):
			var r: PackedStringArray = rows[i]
			if r.size() > int(c.key):
				have[String(r[c.key])] = true
	var out := PackedStringArray()
	for k: Variant in wanted:
		if not have.has(String(k)):
			out.append(String(k))
	return out

## Share of rows translated into `lang`, 0..1 (1 for an empty table).
static func coverage(rows: Array, lang: String = "en") -> float:
	var n := rows.size() - 1
	if n <= 0:
		return 1.0
	return 1.0 - float(missing(rows, lang).size()) / float(n)

## The placeholders of `s` in order ("%%" is not one).
static func specs(s: String) -> PackedStringArray:
	var re := RegEx.new()
	re.compile("%[+\\-0-9.]*[dsf]|\\{[a-z_0-9]+\\}")
	var out := PackedStringArray()
	for m: RegExMatch in re.search_all(s):
		out.append(m.get_string())
	return out

static func _cols(rows: Array, col: String) -> Dictionary:
	if rows.is_empty():
		return {}
	var head: PackedStringArray = rows[0]
	var k := head.find("key")
	var t := head.find(col)
	if k < 0 or t < 0:
		return {}
	return { "key": k, "ru": head.find("ru"), "tr": t }

## QA-05 static check: Cyrillic string literals that reach the screen without
## Loc.t in one line of GDScript — an argument of draw_string /
## draw_string_outline / draw_multiline_string / draw_char, or the right side of
## `<node>.text =`, `.tooltip_text =`, set_tab_title(), add_item(). A literal
## is fine when it sits inside an open Loc.t( / Loc.key( / tr( on that line
## (or GameSettings.prompt(, which translates the key prompt it is given).
## Local `var text := "…"` is not a sink (it is checked where it is drawn, and
## the l10n screen walk catches the rest at run time). Comments are skipped.
## Returns [{line (1-based), text}] per bare literal. Pure.
static func bare_literals(src: String) -> Array:
	var out: Array = []
	var sink := RegEx.create_from_string("draw_string|draw_string_outline|draw_multiline_string|draw_char|\\.(text|tooltip_text|placeholder_text)\\s*\\+?=|set_tab_title\\(|add_item\\(")
	var lit := RegEx.create_from_string("\"((?:[^\"\\\\]|\\\\.)*)\"")
	var cyr := RegEx.create_from_string("[\u0410-\u044F\u0401\u0451]")
	var opener := RegEx.create_from_string("(Loc\\.t|Loc\\.key|GameSettings\\.prompt|\\btr)\\(")
	var lines := src.split("\n")
	for i in lines.size():
		var l: String = lines[i]
		if l.strip_edges().begins_with("#") or sink.search(l) == null:
			continue
		var spans := _wrapped_spans(l, opener)
		for m: RegExMatch in lit.search_all(l):
			if _in_comment(l, m.get_start()) or cyr.search(m.get_string(1)) == null:
				continue
			var inside := false
			for s: Vector2i in spans:
				if m.get_start() > s.x and m.get_end() <= s.y:
					inside = true
					break
			if not inside:
				out.append({ "line": i + 1, "text": m.get_string(1) })
	return out

## [start, end) spans of every `Loc.t(…)`-style call on `l`, by paren depth
## (quotes respected; an unclosed call runs to the line end).
static func _wrapped_spans(l: String, opener: RegEx) -> Array:
	var out: Array = []
	for m: RegExMatch in opener.search_all(l):
		var depth := 0
		var q := false
		var j := m.get_end() - 1
		var stop := l.length()
		while j < l.length():
			var c := l[j]
			if q:
				if c == "\\":
					j += 1
				elif c == "\"":
					q = false
			elif c == "\"":
				q = true
			elif c == "(":
				depth += 1
			elif c == ")":
				depth -= 1
				if depth == 0:
					stop = j + 1
					break
			j += 1
		out.append(Vector2i(m.get_end() - 1, stop))
	return out

## True when column `at` of `l` is after a `#` that is outside quotes.
static func _in_comment(l: String, at: int) -> bool:
	var q := false
	var j := 0
	while j < at:
		var c := l[j]
		if q and c == "\\":
			j += 1
		elif c == "\"":
			q = not q
		elif c == "#" and not q:
			return true
		j += 1
	return false
