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
