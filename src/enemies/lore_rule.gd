## «Закон нечисти» (redesign-plan §3 СВ-2, У-7): every enemy family and every
## elite mark keeps a folk-tale rule (enemies.json "_lore": families, marks;
## a kind row may carry its own "lore_rule"). A hit that carries the rule's
## remedy (Hit.mods "lore_tag" from the secondary weapon's subweapons.json
## lore_tag, or a Flare for trigger "flare") opens the weakness window of the
## rule's effect (tuning "lore".effects): a stun, a damage multiplier and, for a
## mark rule, the mark switched off. An elite in its window (or broken by
## Надлом) is finished like a small boss by a Flare, a combo finisher or a
## second remedy: hitstop, ring, flash, «По закону!», no death blast.
## «Чем светить» (status/tz CD-5 + SD-02): the weakness works only while the
## target is lit (hero amulet circle, sparks, braziers, a Flare's reveal): a
## remedy in the dark opens nothing and an open window adds nothing outside
## light. The sign of the rule floats over an elite above the room layer, shown
## only inside light (the single reveal mode "light"); overcharge shows every
## sign. Lair bosses answer to the same rule through BossLore. Летопись steps
## live in MetaState.lore_level.
## This node is the per-enemy component (Enemy.lore); the rules are static.
class_name LoreRule
extends Node2D

## Above the room layer (Ward.Z = 50), below the Flare light (60).
const Z: int = 55
## Ink outline of the comic look.
const INK: Color = Color("#0e0a08")
## Prefix of mark rule ids in MetaState.lore_level.
const MARK_PREFIX: String = "mark_"

var enemy: Enemy
## The rules this enemy answers to: [{id, trigger, effect, reveal}], mark rule first.
var rules: Array[Dictionary] = []
## Seconds of the open weakness window; the rule that opened it.
var window_t: float = 0.0
var window_rule: Dictionary = {}
## The elite was finished by its rule.
var finished: bool = false
## Shown alpha of the sign (fades toward visible / hidden).
var sign_a: float = 0.0
## Meta the Летопись steps are read from (Game.meta in play; tests set their own).
var meta: MetaState
var _met_noted: bool = false
var _anim: float = 0.0

# ---------------- pure rules ----------------

## The "_lore" block of the enemies table.
static func lore_table(enemies: Dictionary) -> Dictionary:
	var l: Variant = enemies.get("_lore", {})
	return l if l is Dictionary else {}

## Family id of `kind`: the row's own lore_rule.family, else the family that
## lists it, else the family of its base (a reskin); "" = none.
static func family_of(kind: String, enemies: Dictionary) -> String:
	var row: Variant = enemies.get(kind, {})
	if row is Dictionary and (row as Dictionary).get("lore_rule") is Dictionary:
		var f := String(((row as Dictionary).lore_rule as Dictionary).get("family", ""))
		if f != "":
			return f
	var fams: Dictionary = lore_table(enemies).get("families", {})
	for f: String in fams:
		if kind in ((fams[f] as Dictionary).get("kinds", []) as Array):
			return f
	if row is Dictionary and (row as Dictionary).get("base") is String and String(row.base) != kind:
		return family_of(String(row.base), enemies)
	return ""

## The family rule of `kind`: {id, trigger, effect, reveal}, {} when none. A row's
## own lore_rule fields override the family's.
static func rule_of(kind: String, enemies: Dictionary) -> Dictionary:
	var f := family_of(kind, enemies)
	var fam: Dictionary = (lore_table(enemies).get("families", {}) as Dictionary).get(f, {})
	var r: Dictionary = (fam.get("lore_rule", {}) as Dictionary).duplicate()
	var row: Variant = enemies.get(kind, {})
	if row is Dictionary and (row as Dictionary).get("lore_rule") is Dictionary:
		r.merge(((row as Dictionary).lore_rule as Dictionary), true)
	if r.is_empty() or f == "":
		return {}
	r["id"] = f
	r.erase("family")
	return r

## The rule of elite mark `mark` with id "mark_<mark>", {} when none.
static func mark_rule(mark: String, enemies: Dictionary) -> Dictionary:
	var m: Dictionary = (lore_table(enemies).get("marks", {}) as Dictionary).get(mark, {})
	if not m.get("lore_rule") is Dictionary:
		return {}
	var r: Dictionary = (m.lore_rule as Dictionary).duplicate()
	r["id"] = MARK_PREFIX + mark
	return r

## Every rule an enemy of `kind` with `mark` ("" = ordinary) answers to, mark rule first.
static func rules_for(kind: String, mark: String, enemies: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if mark != "":
		var mr := mark_rule(mark, enemies)
		if not mr.is_empty():
			out.append(mr)
	var fr := rule_of(kind, enemies)
	if not fr.is_empty():
		out.append(fr)
	return out

## The remedy a hit carries: "flare" for a Flare, else Hit.mods lore_tag ("" = none).
static func hit_tag(hit: Hit) -> String:
	if hit.kind == Hit.Kind.FLARE:
		return "flare"
	return String(hit.mods.get("lore_tag", ""))

## True when remedy `tag` answers `rule`.
static func matches(rule: Dictionary, tag: String) -> bool:
	return tag != "" and String(rule.get("trigger", "")) == tag

## True when the sign of a rule is shown: overcharge shows every sign; else
## inside light from step `sign_level` (CD-5: "light" is the only reveal mode,
## `_reveal` is kept for old rows).
static func sign_visible(_reveal: String, lit: bool, over: bool, level: int, sign_level: int) -> bool:
	if over:
		return true
	return lit and level >= sign_level

## CD-5 «Чем светить»: the weakness answers only in light; a Flare carries its
## own light, so its hit always counts. Pure.
static func weak_works(lit: bool, tag: String) -> bool:
	return lit or tag == "flare"

## Летопись step for `kills` of a rule: 0 unknown, 1 met, 2 habit (habit_kills),
## 3 full tale (full_kills, or one lore finish).
static func level_for(met: bool, kills: int, finishes: bool, cfg: Dictionary) -> int:
	if finishes or kills >= int(cfg.get("full_kills", 30)):
		return 3
	if kills >= int(cfg.get("habit_kills", 10)):
		return 2
	return 1 if met or kills > 0 else 0

## Current step of rule `id` in `meta`.
static func level_of(meta: MetaState, id: String) -> int:
	return int(meta.lore_level.get(id, 0)) if meta else 0

## Records a meeting (wake) with rule `id`; returns the step.
static func note_met(meta: MetaState, id: String, cfg: Dictionary) -> int:
	return _note(meta, id, 0, false, cfg)

## Records a kill of an enemy answering to rule `id` (`finish` = finished by it).
static func note_kill(meta: MetaState, id: String, finish: bool, cfg: Dictionary) -> int:
	return _note(meta, id, 1, finish, cfg)

static func _note(meta: MetaState, id: String, kills: int, finish: bool, cfg: Dictionary) -> int:
	if meta == null or id == "":
		return 0
	var k := int(meta.lore_kills.get(id, 0)) + kills
	meta.lore_kills[id] = k
	var lv := maxi(level_of(meta, id), level_for(true, k, finish, cfg))
	meta.lore_level[id] = lv
	return lv

## True when this hit finishes the elite: an elite, its window open (or Надлом
## broken), and the hit is a Flare, a combo finisher or the rule's remedy.
static func can_finish(elite: bool, window_open: bool, broken: bool, tag: String, combo_finisher: bool, rule: Dictionary) -> bool:
	if not elite or not (window_open or broken):
		return false
	return tag == "flare" or combo_finisher or matches(rule, tag)

## Codex text of rule `id` at `level` (entry = families/marks row of _lore).
static func codex_text(entry: Dictionary, rule: Dictionary, level: int, cfg: Dictionary, kind_names: String) -> String:
	if level <= 0:
		return "???"
	var rem: Dictionary = (cfg.get("remedies", {}) as Dictionary).get(String(rule.get("trigger", "")), {})
	var lines: PackedStringArray = []
	if kind_names != "":
		lines.append("Кто: " + kind_names)
	if level == 1:
		lines.append("Встречен. Закон не разгадан: одолей ещё (%d)." % int(cfg.get("habit_kills", 10)))
	else:
		lines.append("Повадка: " + String(entry.get("habit", "")))
		lines.append("Средство: " + String(rem.get("name", rule.get("trigger", "?"))))
		lines.append("Слабость работает, пока враг явлен (не призрак Нави).")
	if level >= 3:
		lines.append("")
		lines.append(String(entry.get("tale", "")))
	else:
		lines.append("Сказка Баюна откроется после %d побед или добивания по закону." % int(cfg.get("full_kills", 30)))
	return "\n".join(lines)

## Летопись entries of every rule (families, then marks) for `meta`:
## [{title, known, text, glyph}]. known = step ≥ 1; the text grows by step.
static func codex_entries(meta: MetaState, enemies: Dictionary, cfg: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var lt := lore_table(enemies)
	var fams: Dictionary = lt.get("families", {})
	for f: String in fams:
		var fam: Dictionary = fams[f]
		var names: PackedStringArray = []
		for k: String in fam.get("kinds", []):
			names.append(String((enemies.get(k, {}) as Dictionary).get("name", k)))
		var r: Dictionary = fam.get("lore_rule", {})
		var lv := level_of(meta, f)
		out.append({ "title": "Закон: " + String(fam.get("name", f)), "known": lv > 0, "glyph": String(r.get("trigger", "")) if lv >= 2 else "",
			"text": codex_text(fam, r, lv, cfg, ", ".join(names)) })
	var marks: Dictionary = lt.get("marks", {})
	for m: String in marks:
		var mk: Dictionary = marks[m]
		var r: Dictionary = mk.get("lore_rule", {})
		var lv := level_of(meta, MARK_PREFIX + m)
		out.append({ "title": String(mk.get("name", m)), "known": lv > 0, "glyph": String(r.get("trigger", "")) if lv >= 2 else "",
			"text": codex_text(mk, r, lv, cfg, "элиты с метой «%s»" % String(EliteMarks.info(m, Tune.data).get("name", m))) })
	return out

# ---------------- the component ----------------

## Makes the component for `e` (null when the kind answers to no rule).
static func attach(e: Enemy) -> LoreRule:
	if e.boss or e.prop:
		return null
	var rs := rules_for(e.kind_id, e.mark, Tune.table("enemies"))
	if rs.is_empty():
		return null
	var c := LoreRule.new()
	c.enemy = e
	c.rules = rs
	c.meta = Game.meta if Game else null
	c.name = "LoreRule"
	e.add_child(c)
	e.died.connect(c._on_died)
	return c

## A kill counts for every rule of the enemy (a finish by the rule opens the tale).
func _on_died(_e: Enemy, hit: Hit) -> void:
	var fin := hit != null and bool(hit.mods.get("lore_finish", false))
	for r in rules:
		note_kill(meta, String(r.id), fin, _cfg())

func _cfg() -> Dictionary:
	var c: Variant = Tune.data.get("lore", {})
	return c if c is Dictionary else {}

func _effect(rule: Dictionary) -> Dictionary:
	return ((_cfg().get("effects", {}) as Dictionary).get(String(rule.get("effect", "")), {}) as Dictionary)

func _ready() -> void:
	top_level = true
	z_as_relative = false
	z_index = Z

## Called by Enemy.hurt() before damage: opens a window or finishes the elite.
## Returns the damage multiplier, or -1 for the lethal finishing blow.
func on_hit(hit: Hit) -> float:
	if enemy == null or finished:
		return 1.0
	var tag := hit_tag(hit)
	var elite := enemy.mark != ""
	var bm := enemy.break_meter()
	var broken := bm != null and bm.broken()
	for r in rules:
		if can_finish(elite, window_t > 0.0, broken, tag, hit.finisher and hit.kind == Hit.Kind.STRIKE, r if window_rule.is_empty() else window_rule):
			_finish(hit)
			return -1.0
	if not weak_works(_lit(), tag):
		return 1.0  # CD-5: no light, no weakness
	for r in rules:
		if matches(r, tag):
			_open(r)
			return float(_effect(r).get("dmg_mult", 1.0))
	if window_t > 0.0:
		return float(_effect(window_rule).get("dmg_mult", 1.0))
	return 1.0

## Opens the weakness window of `rule`: stun, word, the mark switched off.
func _open(rule: Dictionary) -> void:
	var eff := _effect(rule)
	var k := 1.0 if enemy.mark != "" else float(_cfg().get("plain_k", 0.6))
	enemy.stun = maxf(enemy.stun, float(eff.get("stun", 1.0)) * k)
	window_t = float(eff.get("time", 2.0)) * k
	window_rule = rule
	enemy._mark().say(String(eff.get("word", "Закон!")), window_t)
	if bool(eff.get("mark_off", false)):
		_mark_off()
	note_met(meta, String(rule.id), _cfg())
	Audio.play_at(&"spirit_vanish", enemy.position)

## Switches the elite's mark off for the window (douse, unmask, unward, hush).
func _mark_off() -> void:
	match enemy.mark:
		"fire":
			enemy.trail_t = maxf(enemy.trail_t, window_t)
		"blink":
			enemy.blink_t = 0.0
			enemy.blink_fade = 0.0
		"ward":
			enemy.ward = 0.0
			enemy.ward_t = 0.0
		"call":
			enemy.called = int(Tune.f("call_max"))
			enemy.howl = 0.0

## The finishing blow «по закону»: hitstop, shake, flash, ring, no death blast.
func _finish(hit: Hit) -> void:
	finished = true
	window_t = 0.0
	hit.mods["lore_finish"] = true
	hit.mods["lore_ids"] = rules.map(func(r: Dictionary) -> String: return String(r.id))
	enemy.mark_blast_t = -1.0
	var c := _cfg()
	var w := enemy.world
	if w:
		w.request_hitstop(float(c.get("finish_hitstop", 0.14)))
		w.add_shake(float(c.get("finish_shake", 10.0)))
		w.add_flash(float(c.get("finish_flash", 0.35)))
		w.add_ring(enemy.center(), float(c.get("finish_ring", 160.0)))
	enemy._mark().say("По закону!", 1.2)
	Audio.play_at(&"amulet_crack", enemy.position)
	_anim = 0.0

func _lit() -> bool:
	return enemy.in_light()

func _over() -> bool:
	var w := enemy.world
	return w != null and w.player != null and is_instance_valid(w.player) and w.player.amulet != null and w.player.amulet.is_over()

## Height of the sign row in the enemy's label stack: glyph and its caption.
func stack_height() -> float:
	return float(_cfg().get("sign_size", 20.0)) * 2.15 + 26.0

## The rules whose sign shows now (an elite only; the open window always shows).
func shown_rules() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if enemy == null or enemy.mark == "" or enemy.asleep:
		return out
	var lit := _lit() or not TrophyRules.passive(enemy.world, "see_signs").is_empty()  # Железное веко (БС-1)
	var over := _over()
	for r in rules:
		if (window_t > 0.0 and r == window_rule) or sign_visible(String(r.get("reveal", "light")), lit, over, level_of(meta, String(r.id)), int(_cfg().get("sign_level", 1))):
			out.append(r)
	return out

func _process(dt: float) -> void:
	if enemy == null or not is_instance_valid(enemy):
		queue_free()
		return
	_anim += dt
	if window_t > 0.0 and not enemy.dead:
		window_t = maxf(0.0, window_t - dt)
		if bool(_effect(window_rule).get("mark_off", false)):
			_mark_off()
	if not _met_noted and not enemy.asleep and not enemy.dead:
		_met_noted = true
		for r in rules:
			note_met(meta, String(r.id), _cfg())
	var want := 1.0 if not shown_rules().is_empty() and not enemy.dead else 0.0
	if finished:
		want = 1.0 if _anim < 0.8 else 0.0
	sign_a = move_toward(sign_a, want, float(_cfg().get("sign_fade", 5.0)) * dt)
	# The sign row sits in the enemy's label stack (Enemy.label_y), its glyph
	# centre one glyph radius above the slot bottom.
	global_position = enemy.global_position + Vector2(0, enemy.label_y("sign") - float(_cfg().get("sign_size", 20.0)) * 1.15)
	visible = sign_a > 0.01
	queue_redraw()

func _draw() -> void:
	var shown: Array[Dictionary] = []
	for r in (shown_rules() if not finished else rules):
		# One sign per remedy (a mark rule and a family rule may share it).
		if not shown.any(func(o: Dictionary) -> bool: return o.trigger == r.trigger):
			shown.append(r)
	if shown.is_empty():
		return
	var s := float(_cfg().get("sign_size", 20.0))
	var rem: Dictionary = _cfg().get("remedies", {})
	var font: Font = UiFont.get_font()
	# Each sign is as wide as its caption (QA r2: «осиновый кол» ran into «мак»).
	var ws: Array[float] = []
	var total := 0.0
	for r in shown:
		var nm0 := String((rem.get(String(r.get("trigger", "")), {}) as Dictionary).get("name", r.get("trigger", "")))
		ws.append(maxf(s * 2.6, font.get_string_size(Loc.t(nm0), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(16)).x + 12.0))
		total += ws[-1]
	var cx := -total / 2.0
	for i in shown.size():
		var r := shown[i]
		var at := Vector2(cx + ws[i] / 2.0, 0)
		cx += ws[i]
		var trig := String(r.get("trigger", ""))
		var col := Color(String((rem.get(trig, {}) as Dictionary).get("colour", "#ffffff")))
		if finished:
			var k := clampf(_anim / 0.8, 0.0, 1.0)
			PaintFx.circle(self, at, s * (1.2 + 3.0 * k), Color(col, 0.5 * (1.0 - k)))
			at.y -= 30.0 * k
		elif window_t > 0.0 and r == window_rule:
			PaintFx.circle(self, at, s * (1.35 + 0.12 * sin(_anim * 10.0)), Color(col, 0.35 * sign_a))
			PaintFx.arc(self, at, s * 1.5, -PI / 2.0, -PI / 2.0 + TAU * window_t / maxf(float(_effect(r).get("time", 1.0)), 0.01), 32, Color(col, sign_a), 3.0)
		draw_glyph(self, trig, at, s, sign_a)
		var nm := String((rem.get(trig, {}) as Dictionary).get("name", trig))
		draw_string_outline(font, at + Vector2(-ws[i] / 2.0, -s - 10), Loc.t(nm), HORIZONTAL_ALIGNMENT_CENTER, ws[i], UiFont.px(16), 5, Color(INK, sign_a))
		draw_string(font, at + Vector2(-ws[i] / 2.0, -s - 10), Loc.t(nm), HORIZONTAL_ALIGNMENT_CENTER, ws[i], UiFont.px(16), Color(col, sign_a))

## Draws the glyph of remedy `kind` (poppy, salt, aspen, wormwood, mirror,
## flare) at `at`, size `s`, alpha `a`: thick ink outline, moonlit colours.
static func draw_glyph(ci: CanvasItem, kind: String, at: Vector2, s: float, a: float) -> void:
	var ink := Color(INK, a)
	PaintFx.circle(ci, at, s * 1.15, Color(Color("#1c1830"), 0.75 * a))
	PaintFx.arc(ci, at, s * 1.15, 0.0, TAU, 32, ink, 3.0)
	match kind:
		"poppy":
			for i in 5:
				var p := at + Vector2.from_angle(TAU * i / 5.0 - PI / 2.0) * s * 0.45
				PaintFx.circle(ci, p, s * 0.42, ink)
			for i in 5:
				var p := at + Vector2.from_angle(TAU * i / 5.0 - PI / 2.0) * s * 0.45
				PaintFx.circle(ci, p, s * 0.33, Color(Color("#d8323a"), a))
			PaintFx.circle(ci, at, s * 0.24, ink)
			for i in 6:
				PaintFx.circle(ci, at + Vector2.from_angle(TAU * i / 6.0) * s * 0.14, 1.5, Color(Color("#e9d27a"), a))
		"salt":
			for i in 12:
				var p := at + Vector2.from_angle(TAU * i / 12.0) * s * 0.72
				PaintFx.circle(ci, p, 3.4, ink)
				PaintFx.circle(ci, p, 2.2, Color(Color("#f2eee4"), a))
			var cube := PackedVector2Array([at + Vector2(0, -s * 0.38), at + Vector2(s * 0.34, -s * 0.1), at + Vector2(0, s * 0.3), at + Vector2(-s * 0.34, -s * 0.1)])
			PaintFx.colored_polygon(ci, cube, Color(Color("#f2eee4"), a))
			PaintFx.polyline(ci, cube + PackedVector2Array([cube[0]]), ink, 2.5)
		"aspen":
			var st := PackedVector2Array([at + Vector2(-s * 0.22, -s * 0.8), at + Vector2(s * 0.22, -s * 0.8), at + Vector2(s * 0.22, s * 0.25), at + Vector2(0, s * 0.85), at + Vector2(-s * 0.22, s * 0.25)])
			PaintFx.colored_polygon(ci, st, Color(Color("#b9c98a"), a))
			PaintFx.polyline(ci, st + PackedVector2Array([st[0]]), ink, 3.0)
			PaintFx.line(ci, at + Vector2(-s * 0.08, -s * 0.6), at + Vector2(-s * 0.08, s * 0.2), Color(Color("#6f7d4e"), a), 1.5)
			PaintFx.line(ci, at + Vector2(s * 0.08, -s * 0.5), at + Vector2(s * 0.08, s * 0.1), Color(Color("#6f7d4e"), a), 1.5)
		"wormwood":
			PaintFx.line(ci, at + Vector2(0, s * 0.8), at + Vector2(0, -s * 0.7), ink, 4.0)
			PaintFx.line(ci, at + Vector2(0, s * 0.8), at + Vector2(0, -s * 0.7), Color(Color("#9fb8a0"), a), 2.0)
			for i in 4:
				var y := s * (0.45 - i * 0.35)
				for sd in [-1.0, 1.0]:
					var leaf := PackedVector2Array([at + Vector2(0, y), at + Vector2(sd * s * 0.3, y - s * 0.2), at + Vector2(sd * s * 0.55, y - s * 0.12), at + Vector2(sd * s * 0.25, y + s * 0.02)])
					PaintFx.colored_polygon(ci, leaf, Color(Color("#9fb8a0"), a))
					PaintFx.polyline(ci, leaf + PackedVector2Array([leaf[0]]), ink, 2.0)
			PaintFx.arc(ci, at + Vector2(s * 0.35, -s * 0.85), s * 0.18, PI, TAU * 0.9, 10, Color(Color("#c8c4d8"), 0.8 * a), 2.0)
		"mirror":
			PaintFx.line(ci, at + Vector2(0, s * 0.35), at + Vector2(0, s * 0.9), ink, 7.0)
			PaintFx.line(ci, at + Vector2(0, s * 0.35), at + Vector2(0, s * 0.9), Color(Color("#c9a24a"), a), 4.0)
			PaintFx.circle(ci, at + Vector2(0, -s * 0.12), s * 0.55, ink)
			PaintFx.circle(ci, at + Vector2(0, -s * 0.12), s * 0.46, Color(Color("#c9a24a"), a))
			PaintFx.circle(ci, at + Vector2(0, -s * 0.12), s * 0.36, Color(Color("#bfd8ff"), a))
			PaintFx.line(ci, at + Vector2(-s * 0.18, -s * 0.3), at + Vector2(s * 0.05, -s * 0.05), Color(Color.WHITE, a), 2.0)
		_:
			for i in 8:
				var d := Vector2.from_angle(TAU * i / 8.0)
				PaintFx.line(ci, at + d * s * 0.45, at + d * s * 0.9, ink, 5.0)
				PaintFx.line(ci, at + d * s * 0.45, at + d * s * 0.85, Color(Color("#ffc94a"), a), 2.5)
			PaintFx.circle(ci, at, s * 0.42, ink)
			PaintFx.circle(ci, at, s * 0.33, Color(Color("#ffc94a"), a))
