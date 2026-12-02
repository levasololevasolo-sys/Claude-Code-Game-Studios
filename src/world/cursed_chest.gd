## Заклятый клад (redesign plan У-10 tier 2, ГД-8 = ЛД-10): a nook chest under
## a blue fire. Opening it gives the secret-pocket loot (a rich chest) and
## takes a зарок for vow_time s (mutators.json secrets): kept — bonus_embers;
## broken (RoomMutators.vow_broken) — the blue fire burns fail_hp_pct of max hp.
class_name CursedChest
extends Chest

const INK: Color = Color("#0e0a08")

## The vow row {id, line}.
var vow: Dictionary = {}
## secrets config of mutators.json.
var cfg: Dictionary = {}
## "", "running", "kept", "broken".
var vow_state: String = ""
var vow_left: float = 0.0
var _hp0: float = 0.0
var _t: float = 0.0
var _say_t: float = 0.0

func _physics_process(dt: float) -> void:
	super._physics_process(dt)
	_t += dt
	_say_t = maxf(0.0, _say_t - dt)
	if vow_state != "running":
		return
	var p := world.player if world else null
	if p == null or not is_instance_valid(p):
		return
	vow_left -= dt
	if RoomMutators.vow_broken(String(vow.get("id", "")), p.hp < _hp0 - 0.01, p.flare_t > 0.0):
		vow_state = "broken"
		_say_t = 3.0
		p.hp = maxf(1.0, p.hp - Tune.f("player_hp") * float(cfg.get("fail_hp_pct", 0.2)))
		world.add_flash(0.4)
		return
	_hp0 = p.hp
	if vow_left <= 0.0:
		vow_state = "kept"
		_say_t = 3.0
		if world.director and world.director.run:
			world.director.run.embers += int(cfg.get("bonus_embers", 40))
		world.add_ring(position + Vector2(0, -30), 90.0)

## Opens the chest (rich loot) and starts the vow.
func open() -> void:
	if is_open:
		return
	rich = true
	super.open()
	vow_state = "running"
	vow_left = float(cfg.get("vow_time", 40.0))
	_say_t = 4.0
	var p := world.player if world else null
	_hp0 = p.hp if p else 0.0

## The painted blue fire (PC art, visual audit 2026-12-02).
const FIRE_TEX: String = "res://assets/art/props/blue_fire.png"
var _fire_tex: Texture2D

func _draw() -> void:
	super._draw()
	# Blue fire (синий огонь) around the chest while the vow is not settled.
	if vow_state == "" or vow_state == "running":
		PaintFx.circle(self, Vector2(0, -36), 80.0, Color(0.3, 0.45, 1.0, 0.1))
		if ResourceLoader.exists(FIRE_TEX):
			# Visual audit 2026-12-02: the painted ring of blue flames, two
			# copies breathing out of step (it was seven vector triangles).
			if _fire_tex == null:
				_fire_tex = load(FIRE_TEX) as Texture2D
			for j in 2:
				var sy := 1.0 + 0.12 * sin(_t * (5.0 + j) + j * 2.0)
				var fw := 150.0 * (1.0 - 0.06 * j)
				var fh := fw * float(_fire_tex.get_height()) / float(_fire_tex.get_width()) * sy
				draw_texture_rect(_fire_tex, Rect2(-fw * 0.5, 8.0 - fh, fw, fh), false, Color(1, 1, 1, 0.9 - 0.35 * j))
		for k in (0 if ResourceLoader.exists(FIRE_TEX) else 7):
			var x := -45.0 + k * 15.0
			var hgt := 54.0 + 22.0 * sin(_t * 5.0 + k * 1.7) - absf(x) * 0.3
			var pts := PackedVector2Array([Vector2(x - 11, 0), Vector2(x + sin(_t * 3.0 + k) * 5.0, -hgt), Vector2(x + 11, 0)])
			PaintFx.colored_polygon(self, pts, Color("#3a6cff", 0.5))
			PaintFx.polyline(self, pts, INK, 3.0)
			PaintFx.colored_polygon(self, PackedVector2Array([Vector2(x - 5, 0), Vector2(x, -hgt * 0.55), Vector2(x + 5, 0)]), Color("#bfe0ff", 0.75))
	var txt := ""
	if vow_state == "" and near:
		txt = "Заклятый клад. " + String(vow.get("line", ""))
	elif vow_state == "running":
		txt = "%s  %d" % [String(vow.get("line", "")), ceili(vow_left)]
	elif _say_t > 0.0:
		txt = "Зарок сдержан: +%d углей" % int(cfg.get("bonus_embers", 40)) if vow_state == "kept" else "Зарок нарушен: синий огонь жжёт"
	if txt != "":
		WorldText.glow(self, Vector2(-260, -100), Loc.t(txt), HORIZONTAL_ALIGNMENT_CENTER, 520, UiFont.px(15), Color("#bfe0ff"))
