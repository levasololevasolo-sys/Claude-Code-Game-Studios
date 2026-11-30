## Localization (redesign-plan Т-12 / И-12). Russian is the source language and
## the default; English is read from assets/l10n/strings.csv (key, ru, en,
## context), built by tools/l10n/extract.py and checked by tools/l10n/validate.py.
##
## Draw code calls Loc.t(text) on the string it is about to show. Under "ru" it
## returns the text untouched (no lookup at all). Under another language:
##   1. exact hit on a key (DLG_… text keys, json ids) or on the Russian text;
##   2. template hit: rows whose Russian holds %d / %s / %.1f / {name} become
##      patterns, so "Слот 3 · Пусто" finds "Слот %d · Пусто"; captured %s and
##      {name} parts are translated again (a rune or god name inside a line);
##   3. prefix hit: a row ending in a space ("Цена: ", "против ") is the head
##      of a concatenation; the rest of the text is looked up again;
##   4. otherwise the Russian text is returned (missing en falls back to ru).
## Results are memoised per text. The same table is registered with the
## TranslationServer, so Controls (Label, Button, OptionButton, tab titles)
## translate their exact text without any call.
## Data json files are never edited for translations: everything lives in
## assets/l10n/ so story and balance json can change under other hands.
class_name Loc
extends RefCounted

## Emitted-free by design: screens redraw on Settings.changed.
const CSV_PATH: String = "res://assets/l10n/strings.csv"
## Languages the settings screen offers, in order, with their own names.
const LANGS: Array[String] = ["ru", "en"]
const LANG_NAMES: Dictionary = { "ru": "Русский", "en": "English" }
## Memo cap: a screen that prints counters cannot grow it without end.
const MEMO_MAX: int = 4096

## Current language ("ru" = source, no lookups).
static var lang: String = "ru"
## lang -> { key or ru text -> translation }.
static var _tables: Dictionary = {}
## lang -> Array of { "re": RegEx, "en": String, "need": String }.
static var _templates: Dictionary = {}
static var _memo: Dictionary = {}
static var _loaded: bool = false
static var _registered: Translation = null
## QA-05: when on, every Loc.t() that returns Cyrillic under a non-Russian
## language is recorded here (text -> true). The l10n check reads and clears it.
static var track_misses: bool = false
static var misses: Dictionary = {}

## Translates `text` into the current language; the text itself when there is
## no translation (or the language is Russian).
static func t(text: String) -> String:
	if lang == "ru" or text == "":
		return text
	_ensure()
	if _memo.has(text):
		if track_misses and _has_cyrillic(String(_memo[text])):
			misses[text] = true
		return _memo[text]
	var out := lookup(text, lang, _tables.get(lang, {}), _templates.get(lang, []))
	if track_misses and _has_cyrillic(out):
		misses[text] = true
	if _memo.size() >= MEMO_MAX:
		_memo.clear()
	_memo[text] = out
	return out

## `Loc.t(fmt) % args` with every String argument translated first (QA-05:
## a glued line such as «Хозяин: Кикимора» has no row of its own, so its
## parts are translated before they are put together). Numbers pass as is.
static func f(fmt: String, args: Array) -> String:
	var a: Array = []
	for v: Variant in args:
		a.append(t(v) if v is String else v)
	return t(fmt) % a

## Translation of a keyed line: `key` (DLG_… or a json id) first, then the
## Russian text `ru`, then `ru` itself.
static func key(k: String, ru: String) -> String:
	if lang == "ru":
		return ru
	_ensure()
	var tbl: Dictionary = _tables.get(lang, {})
	if tbl.has(k):
		return tbl[k]
	return t(ru)

## Switches the language (unknown codes fall back to "ru") and points the
## TranslationServer at it so Controls follow.
static func set_lang(l: String) -> void:
	lang = l if LANGS.has(l) else "ru"
	_memo.clear()
	if lang != "ru":
		_ensure()
	TranslationServer.set_locale(lang)

## Index of the current language in LANGS (settings screen option).
static func lang_index() -> int:
	return maxi(0, LANGS.find(lang))

## Pure lookup of `text` in `table` / `templates` (steps 1-3 above); `lng` is
## only passed on to the recursive capture lookups. Tests call it directly.
static func lookup(text: String, lng: String, table: Dictionary, templates: Array) -> String:
	if table.has(text):
		return table[text]
	var stripped := text.strip_edges()
	if stripped != text and stripped != "" and table.has(stripped):
		return text.replace(stripped, String(table[stripped]))
	for tp: Dictionary in templates:
		if tp.has("prefix") or not text.contains(String(tp.need)):
			continue
		var m: RegExMatch = (tp.re as RegEx).search(text)
		if m == null:
			continue
		var caps: Array = []
		for gi in range(1, m.get_group_count() + 1):
			var c := m.get_string(gi)
			caps.append(lookup(c, lng, table, templates) if _has_cyrillic(c) else c)
		return fill(String(tp.en), caps)
	for tp: Dictionary in templates:
		if tp.has("prefix") and text.begins_with(String(tp.prefix)) and text.length() > String(tp.prefix).length():
			return String(tp.en) + lookup(text.substr(String(tp.prefix).length()), lng, table, templates)
	return text

## Puts `caps` into the placeholders of `tmpl` in order (%d, %s, %.Nf, {name}).
static func fill(tmpl: String, caps: Array) -> String:
	var re := _spec_re()
	var out := ""
	var pos := 0
	var i := 0
	for m: RegExMatch in re.search_all(tmpl):
		out += tmpl.substr(pos, m.get_start() - pos)
		if m.get_string() == "%%":
			out += "%"
		else:
			out += String(caps[i]) if i < caps.size() else m.get_string()
			i += 1
		pos = m.get_end()
	return out + tmpl.substr(pos)

## Builds { "re", "en", "need" } for a Russian template `ru` with English `en`;
## empty when `ru` has no placeholder or too little fixed text to be safe.
static func make_template(ru: String, en: String) -> Dictionary:
	var re := _spec_re()
	var ms := re.search_all(ru)
	var n := 0
	for m: RegExMatch in ms:
		if m.get_string() != "%%":
			n += 1
	if n == 0:
		return {}
	var pat := "^"
	var pos := 0
	var longest := ""
	for m: RegExMatch in ms:
		var lit := ru.substr(pos, m.get_start() - pos)
		if lit.length() > longest.length():
			longest = lit
		pat += _escape(lit)
		var s := m.get_string()
		if s == "%%":
			pat += "%"
		elif s == "%d" or s == "%+d":
			pat += "([−+\\-]?\\d+)"
		elif s.ends_with("f"):
			pat += "([−+\\-]?[\\d.,]+)"
		else:
			pat += "(.+?)"
		pos = m.get_end()
	var tail := ru.substr(pos)
	if tail.length() > longest.length():
		longest = tail
	pat += _escape(tail) + "$"
	if not _has_cyrillic(longest) or longest.strip_edges().length() < 2:
		return {}
	var rx := RegEx.new()
	if rx.compile(pat) != OK:
		return {}
	return { "re": rx, "en": en, "need": longest }

## Parses CSV rows (header key,ru,en,context) into { "table", "templates" }
## for column `col`. Rows without a translation are left out (fallback to ru).
static func build(rows: Array, col: String = "en") -> Dictionary:
	var table := {}
	var temps: Array = []
	if rows.is_empty():
		return { "table": table, "templates": temps }
	var head: PackedStringArray = rows[0]
	var ki := head.find("key")
	var ri := head.find("ru")
	var ci := head.find(col)
	if ki < 0 or ri < 0 or ci < 0:
		return { "table": table, "templates": temps }
	for i in range(1, rows.size()):
		var r: PackedStringArray = rows[i]
		if r.size() <= maxi(ki, maxi(ri, ci)):
			continue
		var tr_txt := String(r[ci]).replace("\\n", "\n")
		if tr_txt == "":
			continue
		var ru := String(r[ri]).replace("\\n", "\n")
		table[String(r[ki])] = tr_txt
		if ru != "":
			table[ru] = tr_txt
			var tp := make_template(ru, tr_txt)
			if not tp.is_empty():
				temps.append(tp)
			elif ru.ends_with(" ") and ru.strip_edges().length() >= 2 and _has_cyrillic(ru):
				# A concatenation head ("Цена: " + text): the rest is looked up again.
				temps.append({ "prefix": ru, "en": tr_txt, "need": ru })
	# Longer fixed text first: "Заменит: %s (ур. %d)" before "%s (ур. %d)".
	temps.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return String(a.need).length() > String(b.need).length())
	return { "table": table, "templates": temps }

## Reads a CSV file into rows of PackedStringArray. Empty on a missing file.
static func read_csv(path: String) -> Array:
	var out: Array = []
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return out
	while not f.eof_reached():
		var row := f.get_csv_line()
		if row.size() == 1 and row[0] == "":
			continue
		out.append(row)
	return out

## Drops every cached table (tests, or after a hot reload of the csv).
static func reset() -> void:
	_tables = {}
	_templates = {}
	_memo = {}
	_loaded = false

## Installs a table directly (tests): `rows` as read_csv would return them.
static func load_rows(rows: Array) -> void:
	reset()
	for l in LANGS:
		if l == "ru":
			continue
		var b := build(rows, l)
		_tables[l] = b.table
		_templates[l] = b.templates
	_loaded = true

static func _ensure() -> void:
	if _loaded:
		return
	load_rows(read_csv(CSV_PATH))
	_register()

static func _register() -> void:
	if _registered:
		TranslationServer.remove_translation(_registered)
	var tr_res := Translation.new()
	tr_res.locale = "en"
	var tbl: Dictionary = _tables.get("en", {})
	for k: String in tbl:
		tr_res.add_message(k, String(tbl[k]))
	TranslationServer.add_translation(tr_res)
	_registered = tr_res

static var _spec: RegEx = null
static func _spec_re() -> RegEx:
	if _spec == null:
		_spec = RegEx.new()
		_spec.compile("%%|%[+\\-0-9.]*[dsf]|\\{[a-z_0-9]+\\}")
	return _spec

static func _escape(s: String) -> String:
	var out := ""
	for ch in s:
		if "\\^$.|?*+()[]{}".contains(ch):
			out += "\\" + ch
		else:
			out += ch
	return out

static func _has_cyrillic(s: String) -> bool:
	for ch in s:
		var c := ch.unicode_at(0)
		if (c >= 0x0400 and c <= 0x04FF):
			return true
	return false
