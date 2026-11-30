## Canon word list (r4 ТЗ-WB-01): one in-world word per thing, read from
## assets/data/lexicon.json. Screens and run code ask for a term by id instead
## of spelling it, so «Узелок Пряхи» or «Сторож тропы» is changed in one place.
## The returned text is Russian (the source language); callers pass it through
## Loc.t like any other line.
##
## Example: Lexicon.ru("warden", "Сторож тропы") -> "Сторож тропы".
class_name Lexicon
extends RefCounted

## The data file (term_id -> {ru, en, _means, _used_by}).
const PATH: String = "res://assets/data/lexicon.json"

static var _data: Dictionary = {}
static var _loaded: bool = false

## Every row of lexicon.json, read once. Empty when the file is missing.
static func table() -> Dictionary:
	if not _loaded:
		_loaded = true
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = parsed if parsed is Dictionary else {}
	return _data

## Russian word of `term_id`; `fallback` when the term is missing.
## Example: Lexicon.ru("knot_pryaha") -> "Узелок Пряхи".
static func ru(term_id: String, fallback: String = "") -> String:
	return ru_in(table(), term_id, fallback)

## Pure lookup of `term_id` in an injected `tbl` (tests).
## Example: Lexicon.ru_in({"a": {"ru": "б"}}, "a") -> "б".
static func ru_in(tbl: Dictionary, term_id: String, fallback: String = "") -> String:
	var row: Variant = tbl.get(term_id)
	if row is Dictionary and (row as Dictionary).has("ru"):
		return String(row["ru"])
	return fallback
