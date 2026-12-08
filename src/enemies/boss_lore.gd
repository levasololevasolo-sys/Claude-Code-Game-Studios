## «Чем светить» for a lair boss (status/tz CD-5 + SD-02): the boss answers to
## the same rule as every family of нечисть, scaled up. A remedy hit (a rune
## god or secondary lore_tag in its weak_tags, or any Flare; BossWeakRules
## .hit_verdict) on a LIT boss opens the window `boss_open` (tuning lore
## .effects): dmg_mult for T_win s, break_fill to the Надлом, then cd s before
## the next one. A resisted tag on a lit boss deals resist_mult and says
## «Стоек!». Outside light nothing answers. The glyphs of its remedies float
## over the boss inside light from phase weak_from (the trophy Слово: phase 1),
## replacing the old «Слабость:» line under the bar. Replaces the passive
## spawn multiplier BossWeakRules.dmg_mult (gone).
class_name BossLore
extends LoreRule

var boss_id: String = ""
## The boss row of enemies.json _lore.boss_rules.
var brow: Dictionary = {}
## Window length T_win of this fight (BossWeakRules.window_time).
var t_win: float = 3.0
## Seconds until the next window may open (window + cd after an open).
var cd_t: float = 0.0
var _resist_said: float = 0.0

## Makes the component for lair boss `e` of row `id` with `n` weak build parts
## (BossWeakRules.n_weak); null when the boss has no row.
static func attach_boss(e: Enemy, id: String, n: int) -> BossLore:
	var tbl := BossWeakRules.table()
	var r := BossWeakRules.row(id, tbl)
	if r.is_empty():
		return null
	var c := BossLore.new()
	c.enemy = e
	c.boss_id = id
	c.brow = r
	c.t_win = BossWeakRules.window_time(n, float(c._open_eff().get("time", 3.0)), tbl)
	c.meta = Game.meta if Game else null
	c.name = "BossLore"
	e.add_child(c)
	e.lore = c
	return c

func _open_eff() -> Dictionary:
	return ((_cfg().get("effects", {}) as Dictionary).get("boss_open", {}) as Dictionary)

## The pure decision of one hit (tests): {mult, open, resist}. `lit` = the boss
## is lit; `verdict` = BossWeakRules.hit_verdict; `window` / `cd` = s left now.
static func decide(lit: bool, verdict: int, window: float, cd: float, eff: Dictionary, resist_mult: float) -> Dictionary:
	var m := float(eff.get("dmg_mult", 1.3))
	if not lit:
		return { "mult": 1.0, "open": false, "resist": false }
	if window > 0.0:
		return { "mult": m, "open": false, "resist": false }
	if verdict > 0 and cd <= 0.0:
		return { "mult": m, "open": true, "resist": false }
	if verdict < 0:
		return { "mult": resist_mult, "open": false, "resist": true }
	return { "mult": 1.0, "open": false, "resist": false }

## Called by Enemy.hurt() before damage: the damage multiplier (never a finish).
func on_hit(hit: Hit) -> float:
	if enemy == null or enemy.dead:
		return 1.0
	var lit := weak_works(_lit(), "flare" if hit.kind == Hit.Kind.FLARE else "")
	var eff := _open_eff()
	var d := decide(lit, BossWeakRules.hit_verdict(hit, brow), window_t, cd_t, eff, float(BossWeakRules.table().get("resist_mult", 0.85)))
	if bool(d.open):
		window_t = t_win
		cd_t = t_win + float(eff.get("cd", 8.0))
		var bm := enemy.break_meter()
		if bm:
			bm.add(float(eff.get("break_fill", 15.0)))
		enemy._mark().say(String(eff.get("word", "Раскрыт!")), minf(t_win, 1.6))
		Audio.play_at(&"spirit_vanish", enemy.position)
	elif bool(d.resist) and _resist_said <= 0.0:
		_resist_said = 1.5
		enemy._mark().say(String(eff.get("resist_word", "Стоек!")), 0.9)
	return float(d.mult)

## The phase the glyphs show from (LairBoss.weak_from, else its last phase).
func _from_phase() -> int:
	var wf := int(enemy.get("weak_from")) if "weak_from" in enemy else 0
	if wf > 0:
		return wf
	return int(enemy.call("last_phase")) if enemy.has_method("last_phase") else 1

## True when the glyphs show now: lit and in a phase from weak_from.
func signs_on() -> bool:
	if enemy == null or enemy.dead or enemy.asleep:
		return false
	var ph := int(enemy.get("phase")) if "phase" in enemy else 1
	return ph >= _from_phase() and (_lit() or window_t > 0.0)

func stack_height() -> float:
	return float(_cfg().get("sign_size", 20.0)) * 2.15 + 26.0

func _process(dt: float) -> void:
	if enemy == null or not is_instance_valid(enemy):
		queue_free()
		return
	_anim += dt
	window_t = maxf(0.0, window_t - dt)
	cd_t = maxf(0.0, cd_t - dt)
	_resist_said = maxf(0.0, _resist_said - dt)
	sign_a = move_toward(sign_a, 1.0 if signs_on() else 0.0, float(_cfg().get("sign_fade", 5.0)) * dt)
	global_position = enemy.global_position + Vector2(0, enemy.label_y("sign") - float(_cfg().get("sign_size", 20.0)) * 1.15)
	visible = sign_a > 0.01
	queue_redraw()

func _draw() -> void:
	var tags: Array = brow.get("weak_tags", [])
	if tags.is_empty():
		return
	var s := float(_cfg().get("sign_size", 20.0))
	var gods := Tune.table("gods")
	var gap := s * 2.7
	var x0 := -gap * (tags.size() - 1) / 2.0
	if window_t > 0.0:
		var col := Color("#ffc94a")
		draw_circle(Vector2.ZERO, s * (1.35 + 0.12 * sin(_anim * 10.0)) + gap * (tags.size() - 1) / 2.0, Color(col, 0.18 * sign_a))
		draw_arc(Vector2(0, s * 1.6), s * 0.9, -PI / 2.0, -PI / 2.0 + TAU * window_t / maxf(t_win, 0.01), 32, Color(col, sign_a), 3.0)
	for i in tags.size():
		var at := Vector2(x0 + gap * i, 0)
		var t := String(tags[i])
		if gods.get(t) is Dictionary:
			var gc := Color(String((gods[t] as Dictionary).get("colour", "#ffffff")))
			draw_circle(at, s * 1.15, Color(Color("#1c1830"), 0.75 * sign_a))
			GodGlyph.draw(self, t, at, s * 0.9, Color(gc, sign_a))
		else:
			draw_glyph(self, t, at, s, sign_a)
