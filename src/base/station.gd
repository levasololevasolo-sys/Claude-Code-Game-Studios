## One point of the base (economy-and-meta §3.6): an NPC or the gate, drawn as
## placeholder shapes in the art bible palette (3 px warm-black outline, warm
## light around, the name above, an «E» badge when the hero is near, the gold
## spark when the NPC has a new line, living-world §1.3 step 6). The NPC turns
## to the hero and breathes (references-and-feel rule 18, first cut).
## NPCs with hand-drawn art (NpcSprite, tools/asset-pipeline/npc2d) show it
## instead of the shapes: idle, talk while their line is open, a reaction after;
## the shapes stay as the fallback (`-- --npc-art=shapes`).
class_name Station
extends Node2D

const C_LINE: Color = Color("#120D12")
const C_GOLD: Color = Color("#FFC94A")
const C_LINEN: Color = Color("#F2EAD8")

const GATE_ART: String = "res://assets/art/props/gate_door.webp"

## Row of base.json `stations`.
var row: Dictionary = {}
var near: bool = false
var spark: bool = false
## UX-3 mark of the news: "focus" (the one big pulsing «!»), "dot" (a small grey
## dot: news waits its turn), "news" (a plain «!»), "" none. Set by Base.refocus.
var news_mark: String = ""
## Something here is affordable now (И-8 «⟡», StationMarks.affordable; set by Base).
var afford: bool = false
## -1 = faces left, 1 = right (towards the hero).
var face: float = 1.0
var _t: float = 0.0
## The drawn NPC, null when it falls back to shapes.
var sprite: NpcSprite

## Painted gate (props.py gate_door), null = the drawn shapes.
var _gate_art: Texture2D
## Painted Родовое древо (texture audit 2026-12-08, Midjourney), null = the
## drawn oak.
const OAK_ART: String = "res://assets/art/outpost/rodovoe_drevo.webp"
var _oak_art: Texture2D

func _ready() -> void:
	if row.get("kind", "") == "gate" and ResourceLoader.exists(GATE_ART):
		_gate_art = load(GATE_ART) as Texture2D  # not in _draw (would stay blank)
	if row.get("kind", "") == "legacy" and ResourceLoader.exists(OAK_ART):
		_oak_art = load(OAK_ART) as Texture2D
	if row.get("kind", "") != "gate" and NpcSprite.has_art(id()):
		sprite = NpcSprite.new()
		sprite.npc = id()
		sprite.lit = float(Tune.table("base").get("npc_lit", 0.55))
		# lobby fix 2026-11-30: one figure scale across the yard (base.json npc_scale)
		sprite.scale = Vector2.ONE * npc_scale(id(), Tune.table("base"))
		add_child(sprite)
	# the name and the E key on their own unshaded node above the room layer
	# (QA 2026-11-28: «Пряха Доля», «Кот Баюн» read half-transparent)
	_tag = Node2D.new()
	_tag.z_as_relative = false
	_tag.z_index = Ward.Z + 1
	var m := CanvasItemMaterial.new()
	m.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_tag.material = m
	_tag.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS  # the 2x gate board
	_tag.draw.connect(_draw_tag)
	# redrawn when a modal opens or closes (World._sync_hud): the tree is paused
	# under a dialogue box, so _process would not clear the plate
	_tag.add_to_group(UiState.HINT_GROUP)
	add_child(_tag)

var _tag: Node2D

## The NPC talks (dialogue box open) or stops talking and reacts.
func set_talking(on: bool) -> void:
	if sprite == null:
		return
	if on:
		sprite.set_talking(true)
	else:
		sprite.set_talking(false)
		sprite.react()

## Size factor of NPC `id`'s drawn figure: base.json "npc_scale"[id], 1 when
## unset (the sheets were cut at different sizes). Pure.
static func npc_scale(id: String, base: Dictionary) -> float:
	return float((base.get("npc_scale", {}) as Dictionary).get(id, 1.0))

## Station id ("potap", "gate", ...).
func id() -> String:
	return String(row.get("id", ""))

func _process(dt: float) -> void:
	_t += dt
	if sprite:
		sprite.face = face
	queue_redraw()
	if _tag:
		_tag.queue_redraw()

## Name plate and the E key (drawn by _tag, above the room layer).
func _draw_tag() -> void:
	# lobby fix 2026-11-30: a second «Кот Баюн» plate showed above the open
	# dialogue box; plates, marks and E stand down under any modal screen.
	if UiState.modal_open or _base_busy():
		return
	var font := WorldText.font()
	var h := top_h()
	var label := Loc.t(String(row.get("name", "")))
	var board := Rect2()
	# owner 2026-12-02: no dark plate. The gate wears a nailed wooden board with
	# burnt-in letters; an NPC's name is light text with a warm halo.
	if row.get("kind", "") == "gate":
		var fs := UiFont.px(28)
		var r := WorldText.board_rect(0.0, -h - 40, Vector2(WorldText.size_of(label, fs).x, font.get_height(fs)))
		WorldText.board(_tag, r)
		board = r
		var by := r.position.y + (r.size.y - font.get_height(fs)) * 0.5 + font.get_ascent(fs)
		WorldText.carved(_tag, Vector2(r.position.x, by), label, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs)
	else:
		# RX-25 (visual-audit 2026-12-02): yard names grow at most to 125 % with
		# large text, or neighbouring names and prompts collide.
		WorldText.glow(_tag, Vector2(-200, -h - 70), label, HORIZONTAL_ALIGNMENT_CENTER, 400, mini(UiFont.px(28), 35), C_LINEN)
	# И-8: «!» new line, «⟡» something affordable, above the plate.
	var mk := StationMarks.marks(spark and news_mark != "dot", afford)
	var bm: Dictionary = UnlockFlow.table().get("base_marks", {})
	var still := GameSettings.reduce_motion_on
	for i in mk.size():
		var k := 1.0
		if mk[i] == "news" and news_mark == "focus":
			k = float(bm.get("focus_d", 56)) / float(bm.get("news_d", 40))
			if not still:
				k *= 1.0 + 0.08 * sin(_t * TAU / float(bm.get("pulse_s", 1.2)))
		var bob := 0.0 if still else sin(_t * 4.0 + i) * 4.0
		_draw_mark(Vector2((i - (mk.size() - 1) / 2.0) * 44.0 * maxf(k, 1.0), -h - 128 - (k - 1.0) * 20.0 + bob), mk[i], k)
	if spark and news_mark == "dot":
		var dr := float(bm.get("dot_d", 10)) * 0.5
		var dc := Vector2(0, -h - 116)
		# RX-10 / RX-28 (visual-audit 2026-12-02): a warm ember, not a grey
		# debug-looking dot.
		PaintFx.circle(_tag, dc, dr * 2.2, Color(1.0, 0.75, 0.35, 0.25))
		_tag.draw_circle(dc, dr + 2.0, Color("#0e0a08"))
		_tag.draw_circle(dc, dr, Color("#e0a84a"))
	if near:
		var b := Rect2(-22, -h - 196 if not mk.is_empty() else -h - 146, 44, 40)
		if board.size.x > 0.0:
			# RX-27: the gate's E sits beside its board (above it ran off the screen top)
			b.position = Vector2(board.end.x + 10.0, board.get_center().y - 20.0)
		_tag.draw_rect(b, Color("#21170F", 0.95))
		_tag.draw_rect(b, C_GOLD, false, 2.5)
		_tag.draw_string(font, b.position + Vector2(0, 30), Loc.t("E"), HORIZONTAL_ALIGNMENT_CENTER, b.size.x, UiFont.px(28), C_GOLD)

## True while the yard's Base shows a screen, a dialogue box or a story scene.
func _base_busy() -> bool:
	var b := get_parent()
	return b is Base and ((b as Base).screen != null or (b as Base).story != null)

## Height the plate and the drawing are laid from: the drawn NPC's own height
## when it has art (bot QA 2026-11-28: plates hung at base.json heights, far
## above small figures such as Доля), else base.json `h`.
func top_h() -> float:
	if sprite and NpcSprite.height_of(id()) > 0.0:
		return NpcSprite.height_of(id()) * sprite.scale.y - 40.0
	if String(row.get("kind", "")) == "legacy":
		return float(row.get("h", 160)) * 1.45  # the oak's crown rises over its trunk height
	return float(row.get("h", 160))

func _draw() -> void:
	var font: Font = UiFont.get_font()
	var h := top_h()
	var body := Color(String(row.get("body", "#5B3A24")))
	var trim := Color(String(row.get("trim", "#C8902E")))
	var warm := Color("#FF9A3C")
	# the warm halo belongs to the placeholder shapes: under a drawn NPC its
	# rings ran below the floor as light circles (lobby fix 2026-11-30)
	if sprite == null:
		for k in 4:
			draw_circle(Vector2(0, -h * 0.5), h * (1.6 - k * 0.3), Color(warm, 0.035 + k * 0.012))
	var breathe := sin(_t * TAU / 2.4) * 2.0
	match "drawn" if sprite else String(row.get("kind", "talk")):
		"drawn":
			pass
		"gate" when _gate_art != null:
			var gw := _gate_art.get_width() * (h + 40.0) / _gate_art.get_height()
			draw_texture_rect(_gate_art, Rect2(-gw * 0.5, -h - 36.0, gw, h + 40.0), false)
		"gate":
			for sx: float in [-70.0, 70.0]:
				_box(Rect2(sx - 14, -h, 28, h), Color("#2A1A12"))
			_box(Rect2(-95, -h - 26, 190, 30), Color("#5B3A24"))
			_box(Rect2(-56, -h + 30, 112, h - 30), Color("#1D2433"))
			draw_line(Vector2(0, -h + 30), Vector2(0, 0), Color("#7A5232"), 3.0)
			for k in 5:
				draw_colored_polygon(PackedVector2Array([Vector2(-90 + k * 45, -h - 26), Vector2(-68 + k * 45, -h - 52), Vector2(-46 + k * 45, -h - 26)]), trim)
		"legacy" when _oak_art != null:
			var oh := top_h() + 30.0
			var ow := _oak_art.get_width() * oh / _oak_art.get_height()
			draw_texture_rect(_oak_art, Rect2(-ow * 0.5, -oh + 8.0, ow, oh), false)
		"legacy":
			_draw_oak(float(row.get("h", 160)), body, trim)
		"kapishe":
			_box(Rect2(-18, -h, 36, h), body)
			draw_circle(Vector2(0, -h - 14), 26, C_LINE)
			draw_circle(Vector2(0, -h - 14), 23, body.lightened(0.15))
			draw_circle(Vector2(-8 * face, -h - 18), 4, C_GOLD)
			for k in 3:
				draw_line(Vector2(-18, -h + 30 + k * 40), Vector2(18, -h + 50 + k * 40), trim, 3.0)
			_box(Rect2(46, -36, 60, 36), Color("#2A1A12"))
			for k in 3:
				var fx := 58.0 + k * 18.0
				var fl := 34.0 + sin(_t * 9.0 + k) * 6.0
				draw_colored_polygon(PackedVector2Array([Vector2(fx - 9, -34), Vector2(fx, -34 - fl), Vector2(fx + 9, -34)]), Color(warm, 0.9))
		_:
			var wide := 1.6 if id() == "potap" else 1.0
			var w := h * 0.34 * wide
			var top := -h * 0.72 + breathe
			var robe := PackedVector2Array([Vector2(-w, 0), Vector2(-w * 0.55, top), Vector2(w * 0.55, top), Vector2(w, 0)])
			draw_colored_polygon(robe, C_LINE)
			var inner := PackedVector2Array([Vector2(-w + 4, -3), Vector2(-w * 0.55 + 3, top + 3), Vector2(w * 0.55 - 3, top + 3), Vector2(w - 4, -3)])
			draw_colored_polygon(inner, body)
			draw_line(Vector2(-w * 0.8, -h * 0.2), Vector2(w * 0.8, -h * 0.2), trim, 5.0)
			var hr := h * 0.15 * (1.25 if id() == "potap" else 1.0)
			var head := Vector2(4 * face, top - hr * 0.9)
			if id() in ["potap", "bayun"]:
				for ex: float in [-0.7, 0.7]:
					draw_circle(head + Vector2(hr * ex, -hr * 0.8), hr * 0.38, C_LINE)
					draw_circle(head + Vector2(hr * ex, -hr * 0.8), hr * 0.3, body.lightened(0.1))
			draw_circle(head, hr + 3, C_LINE)
			draw_circle(head, hr, body.lightened(0.18) if id() != "dolya" else Color("#E9DFC9"))
			draw_circle(head + Vector2(hr * 0.45 * face, -hr * 0.1), 3.5, C_GOLD)
			if id() == "dolya":
				var c := Vector2(-w - 40, -h * 0.45)
				draw_arc(c, 38, 0, TAU, 28, Color("#7A5232"), 5.0)
				for k in 4:
					var a := _t * 1.5 + k * PI / 4.0
					draw_line(c - Vector2(cos(a), sin(a)) * 36, c + Vector2(cos(a), sin(a)) * 36, Color("#7A5232"), 2.0)
				draw_line(c, head + Vector2(-hr, hr), Color("#EDE6F2"), 1.5)
			elif id() == "potap":
				_box(Rect2(w + 20, -60, 80, 26), Color("#3A3A40"))
				_box(Rect2(w + 44, -34, 32, 34), Color("#2A2A30"))
				draw_circle(Vector2(w + 60, -70), 10 + sin(_t * 7.0) * 2.0, Color(warm, 0.6))
			elif id() == "sova":
				for k in 3:
					var p := Vector2(w + 30 + k * 26, -h * 0.55 + sin(_t * 2.0 + k) * 4.0)
					draw_line(Vector2(p.x, -h * 0.8), p, Color("#A99C86"), 1.5)
					draw_circle(p, 9, C_LINE)
					draw_circle(p, 7, [C_GOLD, Color("#4F8FE0"), Color("#6FBF5A")][k])
			elif id() == "prorok":
				# Blindfold, a tall staff with an eye, the gods' colours circling it.
				draw_line(head + Vector2(-hr, -hr * 0.15), head + Vector2(hr, -hr * 0.15), trim, 5.0)
				var sx := w + 26.0
				draw_line(Vector2(sx, 0), Vector2(sx, -h - 20), C_LINE, 7.0)
				draw_line(Vector2(sx, 0), Vector2(sx, -h - 20), Color("#7A5232"), 4.0)
				var eye := Vector2(sx, -h - 34)
				draw_circle(eye, 22, Color(trim, 0.35))
				draw_circle(eye, 13, C_LINE)
				draw_circle(eye, 10, C_LINEN)
				draw_circle(eye, 5, trim)
				var cols: Array = []
				for g: String in Tune.table("gods"):
					var r: Variant = Tune.table("gods")[g]
					if r is Dictionary and (r as Dictionary).has("colour") and bool((r as Dictionary).get("toggle", true)):
						cols.append(Color(String((r as Dictionary).colour)))
				for k in cols.size():
					var a := _t * 0.8 + k * TAU / maxf(cols.size(), 1.0)
					draw_circle(eye + Vector2(cos(a) * 48, sin(a) * 18), 5, Color(cols[k], 0.85))

## One station mark at `c` on the tag layer: "news" = a gold «!» medallion,
## "afford" = a moon-blue four-point «⟡» star; thick ink outlines.
## `k` scales the medallion (UX-3: 56 px for the one «!» against 40).
func _draw_mark(c: Vector2, kind: String, k: float = 1.0) -> void:
	_tag.draw_set_transform(c * (1.0 - k), 0.0, Vector2(k, k))
	_draw_mark_at(c, kind)
	_tag.draw_set_transform(Vector2.ZERO)

func _draw_mark_at(c: Vector2, kind: String) -> void:
	var ink := Color("#0e0a08")
	var col := C_GOLD if kind == "news" else Color("#9fd8ff")
	_tag.draw_circle(c, 21.0, Color(col, 0.22))
	_tag.draw_circle(c, 16.0, ink)
	_tag.draw_circle(c, 13.0, Color("#21170F"))
	if kind == "news":
		_tag.draw_rect(Rect2(c + Vector2(-3, -9), Vector2(6, 11)), col)
		_tag.draw_circle(c + Vector2(0, 7), 3.2, col)
	else:
		var pts := PackedVector2Array()
		for k in 8:
			var a := k * TAU / 8.0 - PI / 2.0
			pts.append(c + Vector2.from_angle(a) * (11.0 if k % 2 == 0 else 4.0))
		_tag.draw_colored_polygon(pts, col)
		pts.append(pts[0])
		_tag.draw_polyline(pts, ink, 1.5)

## Родовое древо (navi_legacy.json station): a placeholder oak in the comic
## style — ink-outlined trunk with roots and boughs, four crown clumps (Корни,
## Ствол, Крона, Свет), fern flowers glowing in `trim` among the leaves.
func _draw_oak(h: float, body: Color, trim: Color) -> void:
	var sway := sin(_t * TAU / 5.0) * 3.0
	var leaf := Color("#2F4A2A")
	# roots
	for k in 5:
		var rx := -60.0 + k * 30.0
		draw_line(Vector2(rx * 0.3, -18), Vector2(rx * 1.4, 4), C_LINE, 13.0)
		draw_line(Vector2(rx * 0.3, -18), Vector2(rx * 1.4, 4), body, 7.0)
	# trunk
	var trunk := PackedVector2Array([Vector2(-34, 0), Vector2(-22, -h * 0.55), Vector2(-14, -h * 0.78),
		Vector2(14, -h * 0.78), Vector2(22, -h * 0.55), Vector2(34, 0)])
	draw_colored_polygon(trunk, C_LINE)
	var inner := PackedVector2Array([Vector2(-29, -3), Vector2(-18, -h * 0.55), Vector2(-11, -h * 0.76),
		Vector2(11, -h * 0.76), Vector2(18, -h * 0.55), Vector2(29, -3)])
	draw_colored_polygon(inner, body)
	for k in 4:  # bark strokes
		var y := -20.0 - k * h * 0.15
		draw_line(Vector2(-12 + k * 4, y), Vector2(-4 + k * 4, y - 26), body.darkened(0.45), 3.0)
	# boughs
	for side: float in [-1.0, 1.0]:
		var a := Vector2(side * 12, -h * 0.7)
		var b := Vector2(side * 78 + sway, -h * 0.98)
		draw_line(a, b, C_LINE, 14.0)
		draw_line(a, b, body, 8.0)
	# crown: four clumps, ink rim first
	var clumps := [Vector2(-76 + sway, -h * 1.02), Vector2(-26 + sway, -h * 1.22), Vector2(30 + sway, -h * 1.2), Vector2(80 + sway, -h * 1.0)]
	for c: Vector2 in clumps:
		draw_circle(c, 58.0, C_LINE)
	for i in clumps.size():
		var c: Vector2 = clumps[i]
		draw_circle(c, 52.0, leaf.lightened(0.06 * i))
		draw_circle(c + Vector2(-14, -16), 22.0, leaf.lightened(0.18 + 0.05 * i))
	# fern flowers (Жар-цвет) glow in the leaves
	for k in 6:
		var p: Vector2 = clumps[k % clumps.size()] + Vector2(cos(k * 2.1) * 30.0, sin(k * 1.7) * 24.0)
		var glow := 0.55 + 0.45 * sin(_t * 3.0 + k * 1.3)
		draw_circle(p, 16.0, Color(trim, 0.18 * glow))
		for j in 5:
			var ang := j * TAU / 5.0 + _t * 0.4
			draw_circle(p + Vector2(cos(ang), sin(ang)) * 6.0, 4.5, C_LINE)
			draw_circle(p + Vector2(cos(ang), sin(ang)) * 6.0, 3.2, trim.lightened(0.2 * glow))
		draw_circle(p, 3.0, C_GOLD)

func _box(r: Rect2, c: Color) -> void:
	draw_rect(r.grow(3), C_LINE)
	draw_rect(r, c)
