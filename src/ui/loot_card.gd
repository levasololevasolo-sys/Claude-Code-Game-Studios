## HUD comparison card of the weapon the hero stands by (design/gdd/loot-and-chests.md
## §3.4, owner 2026-11-30: the card over the item hid the enemies). It is
## screen-anchored at the left edge under the run line (loot.json card.pos), away
## from the centre of the frame where the fight is. Compact: name, stars, affix,
## what is in hand, damage / speed / reach «в руках → на полу ▲▼», the take prompt.
## Expanded (the hero stays by the drop `expand_t` s with no enemy within
## `calm_r`): crit, tip, the lore line. Hidden while an enemy is within `hide_r`
## of the hero (the world line over the drop still shows; E still takes).
## Display only: it reads the drops and the hero, it changes nothing.
class_name LootCard
extends Control

var hero: Player
## The drop the card shows (null = hidden).
var drop: WeaponDrop
## Seconds the hero has stood by the current drop.
var dwell: float = 0.0
var expanded: bool = false
var _cfg: Dictionary = {}

func _ready() -> void:
	_cfg = Tune.table("loot").get("card", {})
	mouse_filter = Control.MOUSE_FILTER_IGNORE

## Card width, 1080p px.
func card_w() -> float:
	return float(_cfg.get("w", 420))

## The nearest drop the hero stands by, null when none.
static func pick(drops: Array, at: Vector2) -> WeaponDrop:
	var best: WeaponDrop = null
	var bd := INF
	for n in drops:
		var d := n as WeaponDrop
		if d == null or not d.near or d.weapon == null:
			continue
		var dist := d.position.distance_to(at)
		if dist < bd:
			bd = dist
			best = d
	return best

## Card state from the nearest enemy distance and the dwell time:
## "hidden", "compact" or "full".
static func mode(enemy_d: float, dwell_s: float, cfg: Dictionary) -> String:
	if enemy_d < float(cfg.get("hide_r", 250)):
		return "hidden"
	if dwell_s >= float(cfg.get("expand_t", 0.6)) and enemy_d >= float(cfg.get("calm_r", 420)):
		return "full"
	return "compact"

func _nearest_enemy() -> float:
	var best := INF
	for e: Enemy in get_tree().get_nodes_in_group("enemies"):
		if e.dead or e.prop:
			continue
		best = minf(best, e.position.distance_to(hero.position))
	return best

func _process(dt: float) -> void:
	var d: WeaponDrop = null
	if hero and is_instance_valid(hero) and not hero.dead and not UiState.modal_open:
		d = pick(get_tree().get_nodes_in_group(UiState.HINT_GROUP), hero.position)
	if d != drop:
		dwell = 0.0
	drop = d
	visible = drop != null
	if drop:
		dwell += dt
		var m := mode(_nearest_enemy(), dwell, _cfg)
		visible = m != "hidden"
		expanded = m == "full"
	queue_redraw()

func _draw() -> void:
	if drop == null or not is_instance_valid(drop) or drop.weapon == null:
		return
	var font := UiFont.get_font()
	var k := GameSettings.text_mult
	var w := card_w() * clampf(k, 1.0, 1.4)
	var wpn := drop.weapon
	var cur := drop.held()
	var col := wpn.colour()
	var lh := 26.0 * k
	var rows := [["Урон", "dmg", "%.1f"], ["Скорость", "speed", "%.2f/с"]]
	if wpn.kind == Weapon.ARM:
		rows.append(["Дальность", "reach", "%d px"])
	var h := lh * (3.4 + rows.size()) + 44.0 * k
	var extra: PackedStringArray = []
	var tip := ""
	var tcol := Color(1, 1, 1, 0.75)
	var lore := ""
	if expanded:
		if wpn.kind == Weapon.ARM:
			extra.append(Loc.t(CritRules.describe(wpn.crit())))
		tip = Loc.t(String(wpn.row().get("tip", "")))
		if wpn.kind == Weapon.ARM and wpn.own_moves():
			tip = Loc.t(WeaponDrop.OWN_MOVES) + " · " + tip
		var need := String(wpn.row().get("needs_god", ""))
		if need != "" and not need in hero.build.gods_taken():
			tip += Loc.t(" · нужен %s") % Loc.t(String((Tune.table("gods").get(need, {}) as Dictionary).get("name", need)))
			tcol = Color("#ff7a6a")
		if wpn.kind == Weapon.SUB:
			var g := hero.build.slot_god("strike")
			var gname := Loc.t(String((Tune.table("gods").get(g, {}) as Dictionary).get("name", "")) if g != "" and g != "rod" else "нет")
			tip += Loc.t(" · состояние: бог слота Удар (%s)") % gname
		lore = WeaponDrop.item_line(wpn.id)
		h += lh * (extra.size() + (2.2 if tip != "" else 0.0) + (2.2 if lore != "" else 0.0))
	# UX-08 (visual-audit 2026-12-02): the painted card like the shop and rune
	# offer, the rarity strip and a rarity-tinted rim kept over it.
	if UiArt.draw_nine(self, Rect2(0, 0, w, h), "panel_card", 0.3):
		draw_rect(Rect2(10, 10, 5, h - 20), col)
	else:
		draw_rect(Rect2(0, 0, w, h), Color(0.03, 0.05, 0.06, 0.82))
		draw_rect(Rect2(0, 0, 5, h), col)
		draw_rect(Rect2(0, 0, w, h), Color(col, 0.55), false, 1.5)
	var x := 16.0
	var y := lh
	draw_string(font, Vector2(x, y), Loc.t(String(wpn.row().get("name", wpn.id))), HORIZONTAL_ALIGNMENT_LEFT, w - 110, UiFont.px(22), col)
	WeaponDrop.draw_stars(self, Vector2(w - 90, y - 8 * k), wpn.q, 8.0)
	y += lh
	var af := String(wpn.affix_row().get("name", ""))
	draw_string(font, Vector2(x, y), Loc.t(af) if af != "" else Loc.t("без приставки"), HORIZONTAL_ALIGNMENT_LEFT, w - 32, UiFont.px(18), Color("#ffd27a") if wpn.affix != "" else Color(1, 1, 1, 0.45))
	y += lh
	var held_name := Loc.t(String(cur.row().get("name", cur.id))) if cur else Loc.t("пусто")
	draw_string(font, Vector2(x, y), Loc.t("в руках: %s") % held_name, HORIZONTAL_ALIGNMENT_LEFT, w - 32, UiFont.px(18), Color(1, 1, 1, 0.6))
	y += lh * 0.4
	var a: Dictionary = cur.card_stats() if cur else { "dmg": 0.0, "speed": 0.0, "reach": 0.0 }
	var b: Dictionary = wpn.card_stats()
	var cx := w * 0.42
	for r in rows:
		y += lh
		var key: String = r[1]
		var fmt: String = r[2]
		draw_string(font, Vector2(x, y), Loc.t(r[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(18), Color(1, 1, 1, 0.8))
		var va: String = (fmt % (int(a[key]) if key == "reach" else a[key])) if cur else "—"
		var vb: String = fmt % (int(b[key]) if key == "reach" else b[key])
		draw_string(font, Vector2(cx, y), "%s  →  %s" % [Loc.t(va), Loc.t(vb)], HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(18), Color.WHITE)
		if not is_equal_approx(float(a[key]), float(b[key])):
			WeaponDrop.arrow(self, Vector2(w - 24, y - 6), float(b[key]) > float(a[key]))
	for s in extra:
		y += lh
		draw_string(font, Vector2(x, y), s, HORIZONTAL_ALIGNMENT_LEFT, w - 32, UiFont.px(18), Color("#f0c24a"))
	if tip != "":
		y += lh * 1.2
		draw_multiline_string(font, Vector2(x, y), tip, HORIZONTAL_ALIGNMENT_LEFT, w - 32, UiFont.px(18), 2, tcol)
		y += lh * 1.0
	if lore != "":
		y += lh * 1.2
		draw_multiline_string(font, Vector2(x, y), "«%s»" % Loc.t(lore), HORIZONTAL_ALIGNMENT_LEFT, w - 32, UiFont.px(18), 2, Color("#c8b890"))
		y += lh * 1.0
	var pt := GameSettings.prompt("E — взять")  # the bound key, "" with key prompts off
	if pt != "":
		draw_string(font, Vector2(x, h - 14.0 * k), pt, HORIZONTAL_ALIGNMENT_LEFT, w - 32, UiFont.px(18), Color(1, 1, 1, 0.9))
