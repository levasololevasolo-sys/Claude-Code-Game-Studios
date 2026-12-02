## Boss poster (overhaul plan БС-3): when a lair boss wakes, a lubok card slides
## in over the fight for boss_poster_time s: the boss's painted figure beside a
## parchment plaque in a red-ochre border with her name, nickname and a line of
## the bylina (bosses.json row "poster": {nick, line}). Art:
## assets/art/sprites/boss_posters/<id>.png + boss_posters.json (built by
## tools/asset-pipeline/navart/posters.py). The boss holds still while it shows
## (LairBoss.poster_t). Timings: tuning.json boss_poster_time, boss_poster_in.
## Redesign БС-3: about 1.5 s, a procedural lubok frame (LubokInk: ink, red
## ochre, corner rosettes, halftone at the band's edges) around the card, and
## skippable: jump, strike or interact after boss_poster_skip_after s ends it
## (the boss wakes at once).
class_name BossPoster
extends CanvasLayer

const DIR: String = "res://assets/art/sprites/boss_posters/"
const OUT_TIME: float = 0.4
const SLIDE_PX: float = 90.0
const NAME_COL: Color = Color("#7a1e16")
const NICK_COL: Color = Color("#6a4420")
const LINE_COL: Color = Color("#2e1c12")

## Boss row id (bosses.json), its shown name and the "poster" row.
var boss_id: String = ""
var title: String = ""
var row: Dictionary = {}
## Seconds since the poster appeared and its whole time on screen.
var t: float = 0.0
var total: float = 2.6
var fade_in: float = 0.35
var tex: Texture2D
var _canvas: Node2D
var _m: Dictionary = {}

## Opacity at time `at` of a poster shown for `p_total` s with a `p_in` s
## fade-in and an OUT_TIME s fade-out. Pure (tested).
static func alpha_at(at: float, p_total: float, p_in: float) -> float:
	if at < 0.0 or at >= p_total:
		return 0.0
	var a := clampf(at / maxf(p_in, 0.001), 0.0, 1.0)
	return minf(a, clampf((p_total - at) / OUT_TIME, 0.0, 1.0))

## Poster texture path of boss `id` ("" when the art is missing).
static func art_path(id: String) -> String:
	var p := DIR + id + ".png"
	return p if ResourceLoader.exists(p) else ""

## Shows the poster of boss `b` (its stats "poster" row) on top of the fight.
## Returns null when the boss has no poster row.
static func show_for(b: LairBoss) -> BossPoster:
	var r: Dictionary = b.stats.get("poster", {})
	if r.is_empty():
		return null
	var p := BossPoster.new()
	p.boss_id = b.boss_id
	p.title = b.title if b.title != "" else String(b.stats.get("name", ""))
	p.row = r
	p.total = Tune.f("boss_poster_time")
	p.fade_in = Tune.f("boss_poster_in")
	b.add_child(p)
	return p

func _ready() -> void:
	layer = PostFx.LAYER + 3
	process_mode = Node.PROCESS_MODE_ALWAYS
	var ap := art_path(boss_id)
	tex = load(ap) as Texture2D if ap != "" else null
	_m = _meta()
	_canvas = Node2D.new()
	_canvas.draw.connect(_draw_poster)
	add_child(_canvas)

## Actions that skip the poster.
const SKIP_ACTIONS: Array[StringName] = [&"jump", &"strike", &"interact"]

## Time the poster jumps to when skipped at `at`: straight into its fade-out
## (never back in time). Pure (tested).
static func skip_to(at: float, p_total: float) -> float:
	return maxf(at, p_total - OUT_TIME)

## Skips the poster: it fades out now and the boss stops holding still.
func skip() -> void:
	t = skip_to(t, total)
	var b := get_parent() as LairBoss
	if b and is_instance_valid(b):
		b.poster_t = minf(b.poster_t, total - t)

func _process(dt: float) -> void:
	t += dt
	if t >= total:
		queue_free()
		return
	if t >= Tune.f("boss_poster_skip_after") and t < total - OUT_TIME:
		for a in SKIP_ACTIONS:
			if InputMap.has_action(a) and Input.is_action_just_pressed(a):
				skip()
				break
	_canvas.queue_redraw()

func _meta() -> Dictionary:
	var m: Variant = JSON.parse_string(FileAccess.get_file_as_string(DIR + "boss_posters.json")) if FileAccess.file_exists(DIR + "boss_posters.json") else null
	return m if m is Dictionary else {}

func _draw_poster() -> void:
	var a := alpha_at(t, total, fade_in)
	if a <= 0.0:
		return
	var vp := Vector2(1920, 1080)
	# A dark band across the screen so the card reads over any room, inked
	# and framed like a lubok sheet, halftone fading in from its edges.
	# RB-11 (visual-audit 2026-12-02): the band starts under the HUD's HP bar
	# and loot line (it used to darken them half-way) and the card sits in it.
	var band := Rect2(0, 236, vp.x, 680)
	_canvas.draw_rect(band, Color(0.02, 0.02, 0.03, 0.62 * a))
	LubokInk.halftone(_canvas, band, 26.0, 0.55 * a, Color("#2a2440"))
	LubokInk.border(_canvas, band.grow_individual(-24.0, 0.0, -24.0, 0.0), 14.0, a)
	var size := Vector2(1280, 640)
	var meta := _m
	if meta.has("size"):
		size = Vector2(float(meta.size[0]), float(meta.size[1]))
	var slide := (1.0 - clampf(t / maxf(fade_in, 0.001), 0.0, 1.0)) * SLIDE_PX
	var at := Vector2((vp.x - size.x) / 2.0 - slide, band.position.y + (band.size.y - size.y) / 2.0)
	var mod := Color(1, 1, 1, a)
	var plaque := Rect2(at + Vector2(484, 302), Vector2(712, 206))
	if tex:
		_canvas.draw_texture_rect(tex, Rect2(at, size), false, mod)
		if meta.has("plaque"):
			var q: Array = meta.plaque
			plaque = Rect2(at + Vector2(float(q[0]), float(q[1])), Vector2(float(q[2]), float(q[3])))
	else:
		LubokInk.plaque(_canvas, plaque.grow(20), a)
	var font: Font = UiFont.get_font()
	var w := plaque.size.x
	# UX-15 (visual-audit 2026-12-02): a long (localized) name steps its size
	# down until it fits the plaque instead of spilling past its edge.
	var nfs := 48
	while nfs > 28 and UiFont.title().get_string_size(Loc.t(title), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(nfs)).x > w - 24.0:
		nfs -= 2
	_canvas.draw_string(UiFont.title(), plaque.position + Vector2(0, 46), Loc.t(title), HORIZONTAL_ALIGNMENT_CENTER, w, UiFont.px(nfs), Color(NAME_COL, a))
	_canvas.draw_string(font, plaque.position + Vector2(0, 84), Loc.t(String(row.get("nick", ""))), HORIZONTAL_ALIGNMENT_CENTER, w, UiFont.px(24), Color(NICK_COL, a))
	_canvas.draw_line(plaque.position + Vector2(w * 0.25, 100), plaque.position + Vector2(w * 0.75, 100), Color(NAME_COL, 0.6 * a), 2.0)
	_canvas.draw_multiline_string(font, plaque.position + Vector2(10, 134), Loc.t("«%s»" % String(row.get("line", ""))), HORIZONTAL_ALIGNMENT_CENTER, w - 20, UiFont.px(22), 3, Color(LINE_COL, a))
	if t >= Tune.f("boss_poster_skip_after"):
		# UX-14: readable over the dark band, with the bound keys.
		var hint := Loc.t("прыжок / удар — дальше")
		var kj := GameSettings.key_label("jump")
		var ks := GameSettings.key_label("strike")
		if kj != "" and ks != "":
			hint = "%s / %s — %s" % [kj, ks, Loc.t("дальше")]
		_canvas.draw_string_outline(font, Vector2(vp.x - 540, 870), hint, HORIZONTAL_ALIGNMENT_RIGHT, 440, UiFont.px(24), 5, Color(0, 0, 0, 0.8 * a))
		_canvas.draw_string(font, Vector2(vp.x - 540, 870), hint, HORIZONTAL_ALIGNMENT_RIGHT, 440, UiFont.px(24), Color(0.95, 0.9, 0.8, 0.88 * a))
