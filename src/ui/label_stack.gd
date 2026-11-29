## World-space labels over one enemy, stacked by a single owner (the Enemy,
## Enemy.label_y): the elite mark word, the grudge guard's name / way / knot
## line, the «Закон нечисти» sign row, then the status words on top. Each
## drawer asks for its slot instead of a hard-coded height, so two labels never
## share a line (QA 2026-11-29 r2: level-elite, grudge-guard). Pure.
class_name LabelStack
extends RefCounted

## Gap between two stacked labels, px.
const PAD: float = 6.0

## Lays out `entries` ([[key, height], ...], bottom first) upwards from
## `base` (a y above the hp bar, negative = up). Returns key -> the bottom y
## of that entry, plus "top" -> the y above the last one. A height of 0 still
## gets a slot (no pad added).
static func layout(base: float, entries: Array) -> Dictionary:
	var out := {}
	var y := base
	for e: Array in entries:
		out[String(e[0])] = y
		var hgt := float(e[1])
		if hgt > 0.0:
			y -= hgt + PAD
	out["top"] = y
	return out
