## One boss bar for every boss (UX-5, status/tz/ux-designer.md): the text
## zones of a boss fight in screen space, so they never lie on each other.
##   * the bar at the bottom centre: its fill 960 px wide (a mini boss's 768),
##     its top at 1080 - 48 - 40, in the painted frame (HpBarArt "boss" /
##     "mini": skulls, crest, knot clasps; the lost part a pale ghost that
##     drains, user 2026-12-02); over the frame the name (36 px) and, to its
##     right, «Слабость: …» (26 px, #FFC94A);
##   * the phase / stage banner centred at y = 200, under the HUD zone (0-190);
##   * the boss's line as a bubble at its head, at most boss_bubble_time s,
##     without the «Кикимора:» prefix and without quote marks.
## Nothing else is drawn over the boss's head. Reads the boss (LairBoss.bar_info,
## bubble_anchor, line / line_t, the stage) and changes nothing. layout() is
## pure and tested (tests/unit/ui/boss_bar_test.gd): the HUD, the banner, the
## bar and the hint band never cross.
class_name BossBar
extends Node2D

## The reference screen every rect is laid out for (scaled to the viewport).
const REF: Vector2 = Vector2(1920, 1080)
## HUD zone height at the top (RunHud: hearts, flare, weapon panel).
const HUD_H: float = 190.0
## Safe margin of the screen edges.
const SAFE: float = 48.0
const BAR_W: float = 960.0
const BAR_H: float = 28.0
## Fill width of a mini boss's bar, as a fraction of BAR_W.
const MINI_K: float = 0.8
## Room the painted frame takes round the fill: over / under it and at its
## sides (both arts' worst case at BAR_H, HpBarArt.frame_rect), px.
const FRAME_UP: float = 40.0
const FRAME_SIDE: float = 116.0
## Gap from the bar's top to the bottom safe line.
const BAR_UP: float = 40.0
const BANNER_Y: float = 200.0
const BANNER_W: float = 620.0
const BANNER_H: float = 78.0
## Height of the name / weakness line over the bar.
const NAME_H: float = 52.0
const NAME_FS: int = 36
const WEAK_FS: int = 26
const BUBBLE_FS: int = 24
const BUBBLE_W: float = 520.0
const C_WEAK: Color = Color("#FFC94A")
const C_NAME: Color = Color("#f4ecd8")
const C_BANNER_INK: Color = Color("#7a1e16")

## Msec time a banner was last drawn (banner_showing()).
static var _banner_ms: int = -100000

## The boss shown.
var boss: LairBoss
## Seconds the current line has been shown, and the line it belongs to.
var _line_age: float = 0.0
var _line_seen: String = ""
var _line_t_seen: float = 0.0
## Seconds since the last stage entry (its banner), the name it shows.
var _stage_t: float = 99.0
var _stage_seen: int = 0
## The pale ghost of the part just lost (HpBarArt.lag_step).
var _ghost: float = 1.0
var _hold: float = 0.0
var _last_k: float = 1.0

# ---------------- pure helpers ----------------

## Screen rects of the boss fight for a viewport `vs` (px): hud, banner, bar
## (the fill of the boss's bar), frame (room of its painted frame), name (the name and weakness line over the bar), hint (the band between the
## banner and the name where world hints and the bubble may sit). Scaled from
## the 1920x1080 layout by the smaller axis, centred. Pure.
static func layout(vs: Vector2) -> Dictionary:
	var k := minf(vs.x / REF.x, vs.y / REF.y)
	var hud := Rect2(0, 0, vs.x, HUD_H * k)
	var banner := Rect2((vs.x - BANNER_W * k) * 0.5, BANNER_Y * k, BANNER_W * k, BANNER_H * k)
	var bar := Rect2((vs.x - BAR_W * k) * 0.5, vs.y - (SAFE + BAR_UP) * k, BAR_W * k, BAR_H * k)
	var frame := Rect2(bar.position - Vector2(FRAME_SIDE, FRAME_UP) * k, bar.size + Vector2(FRAME_SIDE, FRAME_UP) * 2.0 * k)
	var name_r := Rect2(bar.position.x, frame.position.y - (NAME_H + 2.0) * k, bar.size.x, NAME_H * k)
	var hint_top := banner.end.y + 16.0 * k
	var hint := Rect2(SAFE * k, hint_top, vs.x - 2.0 * SAFE * k, name_r.position.y - 16.0 * k - hint_top)
	return { "k": k, "hud": hud, "banner": banner, "bar": bar, "frame": frame, "name": name_r, "hint": hint }

## The line as the bubble says it: no «Имя:» prefix, no quote marks. Pure.
static func bubble_text(s: String) -> String:
	var out := s.strip_edges()
	var re := RegEx.create_from_string("^[^:«»\"!?.,]{1,24}:\\s*(?=[«\"])")
	var m := re.search(out)
	if m:
		out = out.substr(m.get_end())
	for q in ["«", "»", "\"", "“", "”", "„"]:
		out = out.replace(q, "")
	return out.strip_edges()

## Opacity of a bubble `age` s old, shown for at most `max_t` s while the boss
## still holds the line `left` s: 0.15 s in, 0.3 s out. Pure.
static func bubble_a(age: float, left: float, max_t: float) -> float:
	var end := minf(max_t - age, left)
	if age < 0.0 or end <= 0.0:
		return 0.0
	return minf(clampf(age / 0.15, 0.0, 1.0), clampf(end / 0.3, 0.0, 1.0))

## Phase banner opacity `t` s into a `dur` s banner (0.2 s in, 0.4 s out). Pure.
static func banner_a(t: float, dur: float) -> float:
	if t < 0.0 or t >= dur:
		return 0.0
	return minf(clampf(t / 0.2, 0.0, 1.0), clampf((dur - t) / 0.4, 0.0, 1.0))

## Rect of a bubble of size `sz` over the head at screen point `head`, kept
## inside `band` (the hint band). Pure.
static func bubble_rect(head: Vector2, sz: Vector2, band: Rect2) -> Rect2:
	var p := Vector2(head.x - sz.x * 0.5, head.y - sz.y - 22.0)
	p.x = clampf(p.x, band.position.x, maxf(band.end.x - sz.x, band.position.x))
	p.y = clampf(p.y, band.position.y, maxf(band.end.y - sz.y, band.position.y))
	return Rect2(p, sz)

# ---------------- node ----------------

## A bar for `b` on its own screen layer (above the post-fx).
static func attach(b: LairBoss) -> BossBar:
	var layer := CanvasLayer.new()
	layer.layer = PostFx.LAYER + 2
	layer.name = "BossBarLayer"
	layer.add_to_group("hud_extra")  # hides and dims with the HUD (visual audit LY-11)
	var bb := BossBar.new()
	bb.boss = b
	layer.add_child(bb)
	b.add_child(layer)
	HpBarArt.warm(["boss", "mini"])
	return bb

## The fill rect of the bar in layout `lay` for art `art` ("mini" is
## shorter, MINI_K of the boss's), centred like the boss's. Pure.
static func fill_rect(lay: Dictionary, art: String) -> Rect2:
	var bar: Rect2 = lay.bar
	if art != "mini":
		return bar
	var w := bar.size.x * MINI_K
	return Rect2(bar.get_center().x - w * 0.5, bar.position.y, w, bar.size.y)

func _process(dt: float) -> void:
	if boss == null or not is_instance_valid(boss):
		return
	if boss.line != _line_seen or boss.line_t > _line_t_seen + 0.01:
		_line_seen = boss.line
		_line_age = 0.0
	_line_t_seen = boss.line_t
	_line_age += dt
	if boss.stage_i != _stage_seen:
		_stage_seen = boss.stage_i
		if boss.stage_i > 0:
			_stage_t = 0.0
	_stage_t += dt
	var lag := HpBarArt.lag_step(_ghost, _hold, _last_k, clampf(maxf(boss.hp, 0.0) / maxf(boss.max_hp, 1.0), 0.0, 1.0), dt, Tune.f("hp_ghost_hold"), Tune.f("hp_ghost_rate"))
	_ghost = lag.x
	_hold = lag.y
	_last_k = lag.z
	# RB-19 / RM-56 (visual-audit 2026-12-02): an open dialogue box sits where
	# the bar is, so the bar fades out under it and back after.
	var talk := not get_tree().get_nodes_in_group(&"dialogue_box").filter(func(n: Node) -> bool: return (n as CanvasItem).is_visible_in_tree()).is_empty()
	self_modulate.a = move_toward(self_modulate.a, 0.0 if talk else 1.0, dt * 4.0)  # modulate is the HUD's
	queue_redraw()

func _draw() -> void:
	if boss == null or not is_instance_valid(boss):
		return
	var vs := get_viewport_rect().size
	var lay := layout(vs)
	var k := float(lay.k)
	var font: Font = UiFont.get_font()
	if not boss.dead:
		_draw_bar(lay, k, font)
	# a Навь stage entry has no BossArena phase: its banner shows here
	if boss.stage_i > 0:
		draw_banner(self, lay.banner, Loc.t(String(boss.stage_row.get("name", ""))), banner_a(_stage_t, Tune.f("boss_banner_time")))
	_draw_bubble(lay, k, font)

func _draw_bar(lay: Dictionary, k: float, font: Font) -> void:
	var info := boss.bar_info()
	var art := String(info.get("art", "boss"))
	var bar := fill_rect(lay, art)
	var hk := clampf(float(info.hp_k), 0.0, 1.0)
	var frame := bar.grow(3.0 * k)
	if HpBarArt.draw(self, art, bar, hk, _ghost, info.colour, info.marks):
		frame = HpBarArt.frame_rect(HpBarArt.row(art), bar)
	else:
		draw_rect(bar.grow(3.0 * k), Color(0.02, 0.02, 0.03, 0.85))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * _ghost, bar.size.y)), Color(HpBarArt.GHOST, 0.8))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * hk, bar.size.y)), info.colour)
		for m: Variant in info.marks:
			var mx := bar.position.x + bar.size.x * float(m)
			draw_line(Vector2(mx, bar.position.y - 3.0 * k), Vector2(mx, bar.end.y + 3.0 * k), Color.WHITE, 2.0)
	var nr: Rect2 = lay.name
	var base_y := nr.end.y - 10.0 * k
	var nfs := int(round(NAME_FS * k))
	var wfs := int(round(WEAK_FS * k))
	var nm := String(info.name)
	var weak := String(info.weak)
	var nw := font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(nfs)).x
	var gap := 28.0 * k
	var ww := font.get_string_size(weak, HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(wfs)).x if weak != "" else 0.0
	var total := nw + (gap + ww if weak != "" else 0.0)
	var x := nr.position.x + maxf((nr.size.x - total) * 0.5, 0.0)
	draw_string_outline(font, Vector2(x, base_y), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(nfs), int(6 * k), Color.BLACK)
	draw_string(font, Vector2(x, base_y), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(nfs), C_NAME)
	if weak != "":
		var wx := x + nw + gap
		var wcol: Color = info.get("weak_colour", C_WEAK)
		draw_string_outline(font, Vector2(wx, base_y), weak, HORIZONTAL_ALIGNMENT_LEFT, nr.end.x - wx, UiFont.px(wfs), int(5 * k), Color.BLACK)
		draw_string(font, Vector2(wx, base_y), weak, HORIZONTAL_ALIGNMENT_LEFT, nr.end.x - wx, UiFont.px(wfs), wcol)
	if String(info.trophy) != "":
		TrophyRules.draw_badge(self, Vector2(frame.position.x - 22.0 * k, bar.get_center().y), String(info.trophy), info.trophy_colour, String(info.get("trophy_icon", "")))

func _draw_bubble(lay: Dictionary, k: float, font: Font) -> void:
	if boss.line == "" or boss.line_t <= 0.0:
		return
	var a := bubble_a(_line_age, boss.line_t, Tune.f("boss_bubble_time"))
	if a <= 0.0:
		return
	var s := bubble_text(Loc.t(boss.line))
	var fs := int(round(BUBBLE_FS * k))
	var w := BUBBLE_W * k
	var tsz := font.get_multiline_string_size(s, HORIZONTAL_ALIGNMENT_CENTER, w, UiFont.px(fs), 2)
	var sz := Vector2(minf(tsz.x, w) + 36.0 * k, tsz.y + 22.0 * k)
	var head := get_viewport().get_canvas_transform() * boss.bubble_anchor()
	var r := bubble_rect(head, sz, lay.hint)
	var tail_x := clampf(head.x, r.position.x + 24.0 * k, r.end.x - 24.0 * k)
	var tail := PackedVector2Array([Vector2(tail_x - 12.0 * k, r.end.y - 1.0), Vector2(tail_x + 12.0 * k, r.end.y - 1.0), Vector2(tail_x, r.end.y + 16.0 * k)])
	var paper := Color(0.95, 0.9, 0.78, 0.95 * a)
	var ink := Color(LubokInk.INK, 0.9 * a)
	# Painted paper and a brush ink edge (visual audit 2026-12-02).
	PaintFx.rect(self, r.grow(3.0), ink)
	PaintFx.colored_polygon(self, PackedVector2Array([tail[0] + Vector2(-3, 0), tail[1] + Vector2(3, 0), tail[2] + Vector2(0, 4)]), ink)
	PaintFx.rect(self, r, paper)
	PaintFx.colored_polygon(self, tail, paper)
	draw_multiline_string(font, r.position + Vector2(18.0 * k, 11.0 * k + font.get_ascent(UiFont.px(fs))), s, HORIZONTAL_ALIGNMENT_CENTER, sz.x - 36.0 * k, UiFont.px(fs), 2, Color(0.16, 0.09, 0.05, a))

## The lubok plaque banner with `text` in `r` at opacity `a` (phase and stage).
static var _banner_sb: StyleBoxTexture = null

## The painted board of the phase banner (world_text's sign board), null
## when the art is missing.
static func _banner_box() -> StyleBoxTexture:
	if _banner_sb == null and ResourceLoader.exists(WorldText.BOARD_TEX):
		_banner_sb = StyleBoxTexture.new()
		_banner_sb.texture = load(WorldText.BOARD_TEX)
		_banner_sb.set_texture_margin_all(28.0)
		_banner_sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	return _banner_sb

static func draw_banner(ci: CanvasItem, r: Rect2, text: String, a: float) -> void:
	if a <= 0.0 or text == "":
		return
	_banner_ms = Time.get_ticks_msec()
	var font: Font = UiFont.get_font()
	var sb := _banner_box()
	if sb:
		# Visual audit 2026-12-02: the painted nailed board, not the flat
		# code plaque with dot corners.
		sb.modulate_color = Color(1, 1, 1, a)
		ci.draw_style_box(sb, r.grow(14.0))
	else:
		LubokInk.plaque(ci, r, a)
	var fs := int(round(40.0 * r.size.y / BANNER_H))
	ci.draw_string(font, r.position + Vector2(0, r.size.y * 0.69), text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, UiFont.px(fs), Color(C_BANNER_INK, a))

## True while a phase / stage banner is on screen (drawn in the last 0.15 s):
## the HUD lesson line (TutorialHint, y 180-236) steps aside for it.
static func banner_showing() -> bool:
	return Time.get_ticks_msec() - _banner_ms < 150
