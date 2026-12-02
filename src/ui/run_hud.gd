## HUD line of the run's loot under the health bar (fix-plan P1-11, design/ux/hud.md):
## «Угли N» and each location resource («Шестерни N», «Сердца N»), with a «+N»
## that rises and fades when a value grows. Display only: reads the RunState the
## injected `get_run` returns; in the base (null run) it shows the home bank
## from `get_meta` instead (review r2 D4: the bank vanished where it is spent).
## 1080p px.
class_name RunHud
extends Control

## Seconds a «+N» stays up.
const POP_TIME: float = 1.3
## Gap between two entries, px.
const GAP: float = 34.0
const FONT: int = 22
## «в запасе N» beside the embers (UX review 2026-11-29: 18 px read as ~10 at 720p).
const NOTE_FONT: int = 21
const EMBER_COL: Color = Color("#ff9a4a")
const RES_COL: Color = Color("#d8cfb4")
## The виток tag («Виток 6», navi-turns.md): Навь violet, a hollow ring before it.
const NAVI_COL: Color = Color("#b9a6e0")

## Returns the current RunState (or null). Injected by World.
var get_run: Callable
## Returns the embers banked at home (MetaState.embers), or -1. Injected by
## World. Unused in a run since UX-2 (the bank shows at the base and in «Сборка»).
var get_bank: Callable
## Returns the MetaState (home bank) or null. Injected by World.
var get_meta_state: Callable
## Returns how far up the line moves (px), injected by World: HeroBars.lift,
## the hidden shield row's height (UX-2: «Угли» rise into its place).
var get_lift: Callable
## Top-left of the line with the shield bar shown, 1080p px (set by World).
var base_pos: Vector2 = Vector2.ZERO
## Last seen value of each entry key (the first sight of a key does not pop).
var _last: Dictionary = {}
## Active pops: {key, n, t}.
var _pops: Array[Dictionary] = []
var _entries: Array[Dictionary] = []
## The виток tag shown after the loot in a run ("" at виток 0 and at the base).
var navi_tag: String = ""
## UX-2: an ember was seen this run (the «Угли» entry stays once it appeared).
var _ember_seen: bool = false
## UX-2: key -> seconds since the entry appeared (the appear pop).
var _born: Dictionary = {}
## True after the first frame of a run (entries there do not pop).
var _started: bool = false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

## Entries to show: embers first (with the home bank when `bank` >= 0), then
## the resources by id. `always` is the current location's resource, shown even
## at 0 so the player sees what this place yields (developer report 2026-11-28:
## one lone «Угли 0» read as "only one resource"). Pure, but for res names.
## `show_embers` false leaves the embers out (UX-2: before the first ember).
static func entries(embers: int, res: Dictionary, bank: int = -1, always: String = "", show_embers: bool = true) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if show_embers:
		out.append({ "key": "embers", "label": "Угли", "n": embers,
			"note": ("в запасе %d" % bank) if bank >= 0 else "" })
	var keys: Array = res.keys()
	if always != "" and not keys.has(always):
		keys.append(always)
	keys.sort()
	for k: String in keys:
		if int(res.get(k, 0)) <= 0 and k != always:
			continue
		var nm := Loc.t(RunDirector.res_name(k))  # QA-05: translated before the capital
		out.append({ "key": k, "label": nm.substr(0, 1).to_upper() + nm.substr(1), "n": int(res.get(k, 0)) })
	return out

## Resource id the location of tier `tier` yields (locations.json "res"), "" if none.
static func loc_res(tier: int) -> String:
	var row: Variant = RunRoute.row(tier)
	return String((row as Dictionary).get("res", "")) if row is Dictionary else ""

## Rises since `last` (key -> int): [{key, n}] for every entry that grew. With
## `last` empty (the first frame of a run) nothing counts; after that a new key
## rose from 0. Pure.
static func rises(last: Dictionary, now: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if last.is_empty():
		return out
	for e: Dictionary in now:
		var was := int(last.get(e.key, 0))
		if int(e.n) > was:
			out.append({ "key": e.key, "n": int(e.n) - was })
	return out

## Adds a rise to `pops`: merges into a live pop of the same key (sum, timer
## restarts). Pure on its arguments.
static func add_pop(pops: Array[Dictionary], key: String, n: int) -> void:
	for p: Dictionary in pops:
		if p.key == key:
			p.n = int(p.n) + n
			p.t = 0.0
			return
	pops.append({ "key": key, "n": n, "t": 0.0 })

## Box of the line's text from its origin at the current text scale (first
## entry, its «+N» pops below not counted). Pure but for the font.
static func text_box() -> Rect2:
	var font := UiFont.get_font()
	var top := 26.0 - font.get_ascent(UiFont.px(FONT))
	return Rect2(22.0, top, 400.0, font.get_ascent(UiFont.px(FONT)) + font.get_descent(UiFont.px(FONT)))

func _process(dt: float) -> void:
	if get_lift.is_valid():
		position = base_pos - Vector2(0.0, float(get_lift.call()))
	var run: RunState = get_run.call() if get_run.is_valid() else null
	if run == null:
		var meta: MetaState = get_meta_state.call() if get_meta_state.is_valid() else null
		_entries = entries(meta.embers, meta.res) if meta else []
		_last.clear()
		_pops.clear()
		_born.clear()
		_ember_seen = false
		_started = false
		navi_tag = ""
		queue_redraw()
		return
	navi_tag = NaviRunLaws.hud_tag(Navi.level)
	# UX-2: no «в запасе» in a run; embers appear with the first one, a resource
	# only while there is some (user 2026-11-30: no «Болотное железо 0»).
	_ember_seen = _ember_seen or run.embers > 0
	_entries = entries(run.embers, run.res, -1, "", HudReveal.embers(true, run.embers, _ember_seen))
	if not _started:
		_last["_run"] = 0  # rises() counts from here: the first ember gets its «+N»
	for e: Dictionary in _entries:
		if not _born.has(e.key):
			_born[e.key] = 0.0 if _started else 999.0
	for k: Variant in _born:
		_born[k] = float(_born[k]) + dt
	_started = true
	for r: Dictionary in rises(_last, _entries):
		add_pop(_pops, String(r.key), int(r.n))
	for e: Dictionary in _entries:
		_last[e.key] = int(e.n)
	for i in range(_pops.size() - 1, -1, -1):
		_pops[i].t = float(_pops[i].t) + dt
		if float(_pops[i].t) >= POP_TIME:
			_pops.remove_at(i)
	queue_redraw()

func _draw() -> void:
	if _entries.is_empty():
		return
	var font := UiFont.get_font()
	var x := 0.0
	var xs: Dictionary = {}
	for e: Dictionary in _entries:
		var col := EMBER_COL if e.key == "embers" else RES_COL
		var txt := "%s %d" % [e.label, int(e.n)]
		var w := font.get_string_size(Loc.t(txt), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(FONT)).x
		# a small diamond token before the text
		var c := Vector2(x + 8, 18)
		var ps := HudReveal.pop_scale(float(_born.get(e.key, 999.0)), float(HudReveal.live().ember_pop_s), GameSettings.reduce_motion_on)
		if ps != 1.0:
			draw_set_transform(Vector2(x, 18) * (1.0 - ps), 0.0, Vector2(ps, ps))
		draw_colored_polygon(PackedVector2Array([c + Vector2(0, -8), c + Vector2(7, 0), c + Vector2(0, 8), c + Vector2(-7, 0)]), col)
		draw_string_outline(font, Vector2(x + 22, 26), Loc.t(txt), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(FONT), 5, Color(0, 0, 0, 0.85))
		draw_string(font, Vector2(x + 22, 26), Loc.t(txt), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(FONT), col)
		var note := String(e.get("note", ""))
		if note != "":
			var nx := x + 22 + w + 10
			draw_string_outline(font, Vector2(nx, 26), Loc.t(note), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(NOTE_FONT), 5, Color(0, 0, 0, 0.85))
			draw_string(font, Vector2(nx, 26), Loc.t(note), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(NOTE_FONT), Color(col, 0.85))
			w += 10 + font.get_string_size(Loc.t(note), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(NOTE_FONT)).x
		draw_set_transform(Vector2.ZERO)
		xs[e.key] = x + 22 + w
		x += 22 + w + GAP
	if navi_tag != "":
		var nc := Vector2(x + 8, 18)
		draw_arc(nc, 7.0, 0.0, TAU, 16, Color(0, 0, 0, 0.85), 5.0)
		draw_arc(nc, 7.0, 0.0, TAU, 16, NAVI_COL, 2.5)
		draw_string_outline(font, Vector2(x + 22, 26), navi_tag, HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(NOTE_FONT), 5, Color(0, 0, 0, 0.85))
		draw_string(font, Vector2(x + 22, 26), navi_tag, HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(NOTE_FONT), NAVI_COL)
	for p: Dictionary in _pops:
		if not xs.has(p.key):
			continue
		var k := float(p.t) / POP_TIME
		var a := clampf(1.6 - k * 1.6, 0.0, 1.0)
		var s := "+%d" % int(p.n)
		# drops in under its entry, off the bars above (review r2 D19)
		var pw := font.get_string_size(Loc.t(s), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(FONT - 2)).x
		var pos := Vector2(float(xs[p.key]) - pw, 50 + 8 * k)
		var col := Color("#ffd27a") if p.key == "embers" else Color("#f0e6c8")
		col.a = a
		draw_string_outline(font, pos, Loc.t(s), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(FONT - 2), 5, Color(0, 0, 0, 0.85 * a))
		draw_string(font, pos, Loc.t(s), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(FONT - 2), col)
