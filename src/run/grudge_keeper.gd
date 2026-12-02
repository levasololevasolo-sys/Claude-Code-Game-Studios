## Plays the Узел гибели in a run (redesign-plan Н-8 / СВ-5; rules: GrudgeRules,
## values: grudge.json). The RunDirector calls lay() after a location's level or
## combat room is built, burn() on entering a lair, death_section() on death.
## lay() swaps one pack of the grudge's section for the killer as a named elite
## («<Вид>, что тебя сгубил», its way shown over it) and lays the SoulKnot by it;
## after hint_after unanswered runs Доля names the guard and its way.
class_name GrudgeKeeper
extends RefCounted

## Lays the knot of `d`'s grudge if it belongs here; `layout` = the rooms-mode
## layout ({} in graph mode). Returns the knot, or null.
static func lay(d: RunDirector, layout: Dictionary = {}) -> SoulKnot:
	var run := d.run
	var g: Dictionary = d.game.meta.grudge
	if run == null or run.grudge_ev != "" or not GrudgeRules.here(g, int(RunRoute.key_in(run.route, run.tier))):
		return null
	var cfg := Tune.table("grudge")
	var sec := int(g.get("section", 1))
	var cands: Array = []
	var spots := {}
	if d.flow and not d.level.is_empty():
		var lv := d.level
		for i in (lv.packs as Array).size():
			var pk: Dictionary = lv.packs[i]
			cands.append({ "id": i, "sec": int((lv.rooms[int(pk.room)] as Dictionary).sec) })
			spots[i] = d.world.level_room.cell_floor(pk.c)
	else:
		var n := int(Tune.f("rooms_per_loc"))
		var want := clampi(n if sec >= GrudgeRules.LAIR else sec, 1, n)
		if run.stage != "room" or run.room_k != want:
			return null
		var packs: Array = layout.get("packs", [])
		for i in packs.size():
			if (packs[i] as Array).is_empty():
				continue
			cands.append({ "id": i, "sec": want })
			spots[i] = Vector2(float(packs[i][0]), Tune.f("ground_y"))
	var pid := GrudgeRules.pick_pack(cands, sec)
	if pid < 0:
		return null
	var at: Vector2 = spots[pid]
	# Guard and knot stand `spread` px apart so their words never overlap, inside the floor span.
	var lo := 60.0
	var hi := float(layout.get("w", at.x + 1000.0)) - 60.0
	if d.flow:
		var sp := d.world.level_room.span_at(at)
		lo = float(sp.x0) + 40.0
		hi = float(sp.x1) - 40.0
	var spread := float(cfg.get("spread", 300))
	var gx := GrudgeRules.spread_x(at.x, spread, lo, hi)
	var kind := String(g.get("kind", ""))
	var guard: Enemy = null
	if kind != "" and Tune.table("enemies").has(kind):
		for e in d.world.get_tree().get_nodes_in_group("enemies"):
			var en := e as Enemy
			if en and en.pack == pid and not en.boss:
				en.remove_from_group("enemies")
				en.queue_free()
		var rng := RandomNumberGenerator.new()
		rng.seed = run.run_seed * 7 + run.tier
		guard = EnemyRoster.make(kind)
		if guard:
			guard.mark = EliteMarks.pick(rng, kind, Tune.data)
			var row: Dictionary = Tune.table("enemies")[kind]
			var y_off := 180.0 if bool(row.get("flies", false)) else 0.0
			d.world.spawn_enemy(guard, Vector2(gx.x, at.y - y_off), pid, true, rng.randi())
			guard.max_hp *= float(cfg.get("guard_hp", 1.0))
			guard.hp = guard.max_hp
			var tag := Tag.new()
			tag.text = Loc.t(GrudgeRules.title(g, cfg))
			tag.rule = GrudgeRules.rule(String(row.get("role", "")), cfg)
			guard.add_child(tag)
			guard.grudge_tag = tag
	var knot := SoulKnot.new()
	knot.world = d.world
	knot.embers = int(g.get("embers", 0))
	knot.guard = guard
	knot.reach = float(cfg.get("reach", 70))
	knot.position = Vector2(gx.y, at.y)
	if guard:
		# The guard's tag carries the knot line while it stands (one label stack).
		(guard.grudge_tag as Tag).knot = knot
	d.world.add_child(knot)
	knot.picked.connect(func(k: SoulKnot) -> void: _on_picked(d, k))
	run.grudge_ev = "placed"
	d._note("grudge: knot laid in section %d (pack %d), %d embers, guard %s" % [sec, pid, knot.embers, kind if guard else "none"])
	if guard and GrudgeRules.hint_due(g, cfg):
		var loc := String(d.loc_row().get("name", ""))
		d._say(GrudgeRules.hint_line(g, loc, String(Tune.table("enemies")[kind].get("role", "")), cfg))
		d._note("grudge: Доля hint (age %d)" % int(g.get("age", 0)))
	return knot

static func _on_picked(d: RunDirector, k: SoulKnot) -> void:
	if d.run == null:
		return
	var cfg := Tune.table("grudge")
	d.run.embers += k.embers
	d.run.grudge_ev = "answered" if k.guard != null else "found"
	d.run.changed.emit(&"embers")
	var rr: RunRng = d.game.get("rng")
	var roll: float = rr.stream("story").randf() if rr else 0.0
	d._say(GrudgeRules.revenge_line(cfg, roll) if k.guard != null else String(cfg.get("unguarded_line", "%d")) % k.embers)
	d._note("grudge: knot picked (%s), +%d embers" % [d.run.grudge_ev, k.embers])

## The hero enters a lair: a laid knot of this location not taken burns.
static func burn(d: RunDirector) -> bool:
	if d.run == null or d.run.grudge_ev != "placed" or not GrudgeRules.here(d.game.meta.grudge, int(RunRoute.key_in(d.run.route, d.run.tier))):
		return false
	d.run.grudge_ev = "burned"
	var n := int(d.game.meta.grudge.get("embers", 0))
	d._say(String(Tune.table("grudge").get("burn_line", "%d")) % n)
	d._note("grudge: knot burned at the lair (%d embers)" % n)
	return true

## Section where the hero fell: LAIR in a lair, the room's sec in graph mode,
## the room number in rooms mode.
static func death_section(d: RunDirector) -> int:
	if d.run.stage == "lair":
		return GrudgeRules.LAIR
	if d.flow and d.flow.cur_room >= 0 and not d.level.is_empty():
		return int((d.level.rooms[d.flow.cur_room] as Dictionary).sec)
	return d.run.room_k

## The guard's name and way over its head, in blood red with the ink outline.
class Tag:
	extends Node2D
	var text: String = ""
	var rule: String = ""
	## The knot this guard holds: its «Узел гибели · N углей» line is drawn here.
	var knot: SoulKnot

	func _process(_dt: float) -> void:
		queue_redraw()

	## Lines (bottom up): knot, way, name. Height in the enemy's label stack.
	func stack_height() -> float:
		return 24.0 + (20.0 if rule != "" else 0.0) + (20.0 if _knot_line() != "" else 0.0)

	func _knot_line() -> String:
		return SoulKnot.label_of(knot.embers) if knot != null and is_instance_valid(knot) and not knot.taken else ""

	func _draw() -> void:
		var e := get_parent() as Enemy
		if e == null or e.dead:
			return
		var ink := Color("#0e0a08")
		# Bottom up in the guard's label stack (Enemy.label_y): knot, way, name.
		var y := e.label_y("grudge") - 4.0
		# the name line's top must clear the HUD band (build check 2026-12-02)
		y += WorldText.below_hud(self, Vector2(0, y - stack_height() - 6.0))
		# Visual audit 2026-12-02: kept inside the screen left and right too
		# (by a wall the name ran off the left edge).
		var ct := get_global_transform_with_canvas()
		var sx := maxf(absf(ct.get_scale().x), 0.01)
		var vw := get_viewport_rect().size.x
		var lx := (ct * Vector2(-220, 0)).x
		var rx := (ct * Vector2(220, 0)).x
		var dx := 0.0
		if lx < 8.0:
			dx = (8.0 - lx) / sx
		elif rx > vw - 8.0:
			dx = (vw - 8.0 - rx) / sx
		var kl := _knot_line()
		if kl != "":
			WorldText.glow(self, Vector2(-200 + dx, y), Loc.t(kl), HORIZONTAL_ALIGNMENT_CENTER, 400, UiFont.px(16), Color("#f0d8a8"))
			y -= 20.0
		if rule != "":
			WorldText.glow(self, Vector2(-220 + dx, y), Loc.t(rule), HORIZONTAL_ALIGNMENT_CENTER, 440, UiFont.px(16), Color("#ffe2a0"))
			y -= 20.0
		WorldText.glow(self, Vector2(-200 + dx, y), Loc.t(text), HORIZONTAL_ALIGNMENT_CENTER, 400, UiFont.px(22), Color("#ff5a40"))
		# A red thread round the feet: the grudge ties it to the hero.
		var r := maxf(e.w, 40.0) * 0.75
		PaintFx.arc(self, Vector2(0, -4), r, PI * 0.05, PI * 0.95, 20, ink, 7.0)
		PaintFx.arc(self, Vector2(0, -4), r, PI * 0.05, PI * 0.95, 20, Color("#c8322a"), 3.5)
