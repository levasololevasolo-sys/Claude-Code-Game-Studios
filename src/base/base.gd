## The base «Застава» between runs (GDD economy-and-meta §3.4-3.6, armor-and-
## hero-progression §3.5, living-world §1). Lives inside World (its Room gives
## the floor, its Player walks): draws the yard, places the stations of
## base.json, picks this visit's lines (DialogueRules) once on entry, and on E
## (or use() from a check) shows the NPC's line, then opens the NPC's menu:
## Потап — armor tiers (the hero's look changes at once), Сова — amulets,
## Чур — Капище Рода rules, Доля — the line. The gate emits gate_used; the
## RunDirector starts the next run. Scene: scenes/base/base.tscn.
class_name Base
extends Node2D

## The hero used the gate.
signal gate_used
## A dialogue box or a menu opened.
signal screen_opened(screen: Control)

var world: World
var meta: MetaState
var rules: DialogueRules
## npc -> line chosen for this visit.
var picked: Dictionary = {}
## npc -> the other lines of the first talk of this visit: a teacher's unlock
## news (UnlockFlow, И-2; said before the picked line, after it when that line
## is a story head, see talk_queue) and the bank's `lead` lines (the Пророк's
## виток laws, seeds that must not lose their window), said right after the
## picked line and the hero's answer to it. See visit_plan().
var leads: Dictionary = {}
## True once this visit's lines are picked (visit_plan). With a navi scene on
## this visit the picks wait until it finished (review3 logic N2), so a line
## the scene makes stale is not picked and the scene's own follow-ups can play.
var planned: bool = false
## True while an NPC's boxes play one after another (use() waits).
var _talking: bool = false
## Id of the hero line hero_say() showed last ("" when none).
var _hero_said: String = ""
## npc -> true once its line was shown this visit.
var heard: Dictionary = {}
var stations: Array[Station] = []
## Open box or menu, null when none.
var screen: Control
## Called after a purchase (the RunDirector writes the save).
var on_change: Callable
## Bank embers last seen (embers_spent detection).
var _embers: int = 0
## The story-layer scene playing on this visit (navi_scenes.json), null when none.
var story: StoryScene

## Builds the yard for `p_world` and `p_meta`; picks and records this visit's lines.
func setup(p_world: World, p_meta: MetaState) -> void:
	world = p_world
	meta = p_meta
	z_index = -1
	rules = DialogueRules.make(Tune.table("dialogue"))
	if meta.wins > 0:
		Legacy.state(meta)  # an old winning save gets its tree (navi-legacy §5 edge 2)
	var freed := _free_captives()
	# Кудель Пряхи (ТЗ-LO-01 edge 3): an old save counts what it already did.
	KudelRules.evaluate(meta, KudelRules.table())
	print("[base] ", KudelRules.log_line(meta, KudelRules.table()))
	if RescueRules.enforce:
		var came := RescueRules.settle(meta, RescueRules.table())
		if not came.is_empty():
			print("[base] came on their own: ", came)
	_add_dressing("back")
	for row: Dictionary in station_rows():
		if not station_open(row, meta):
			continue
		var s := Station.new()
		s.row = named_row(row, meta)
		s.position = Vector2(float(row.x), Tune.f("ground_y"))
		add_child(s)
		stations.append(s)
	_add_dressing("front")
	if NaviStory.next_scene(Tune.table("navi_scenes"), "base_visit", meta) == "":
		plan_visit()
	dress_hero()
	_add_focus_arrow()
	_embers = meta.embers
	_streak_line.call_deferred()
	_mokosh_offer.call_deferred()
	_navi_scene.call_deferred()
	if not freed.is_empty():
		_changed.call_deferred()

## The yard's floor and NPC places (OutpostDressing, assets/data/outpost.json):
## "back" goes under the stations, "front" over them. Skipped with the fallback yard.
func _add_dressing(lay: String) -> void:
	if not has_backdrop_art():
		return
	var d := OutpostDressing.new()
	d.layer = lay
	d.name = "Dressing_" + lay
	add_child(d)

## Офеня left for good (ransom-captives.md §3.8, «Последнее даром»): the
## captives not yet ransomed go free for nothing. Returns the freed ids.
func _free_captives() -> Array[String]:
	var rt := RansomRules.table()
	if not RansomRules.open(meta, rt):
		return []
	for row: Dictionary in station_rows():
		if String(row.get("id", "")) == "ofenya" and gone(row, meta):
			return RansomRules.free_rest(meta, rt)
	return []

## UX-3: a gold arrow at the screen edge toward the «!» NPC when it is off
## screen (OffscreenWarn.edge_point), on its own HUD layer under modal screens.
func _add_focus_arrow() -> void:
	var layer := CanvasLayer.new()
	layer.layer = PostFx.LAYER + 1
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.draw.connect(func() -> void: _draw_focus_arrow(c))
	c.set_process(true)
	layer.add_child(c)
	add_child(layer)
	_arrow_ci = c

var _arrow_ci: Control

func _draw_focus_arrow(c: Control) -> void:
	var st := focus_station()
	if st == null or not is_instance_valid(st) or UiState.modal_open:
		return
	var view := c.get_viewport_rect()
	var p := st.get_global_transform_with_canvas() * Vector2(0, -st.top_h() * 0.5)
	if view.has_point(p):
		return
	var e := OffscreenWarn.edge_point(view, p, Tune.f("offscreen_arrow_inset"))
	var at := Vector2(e.x, e.y)
	var dir := Vector2.from_angle(e.z)
	var side := dir.orthogonal()
	var sz := Tune.f("offscreen_arrow_size") * 1.2
	var tip := at + dir * sz * 0.6
	var pts := PackedVector2Array([tip, at - dir * sz * 0.5 + side * sz * 0.55, at - dir * sz * 0.5 - side * sz * 0.55])
	c.draw_colored_polygon(pts, Color("#0e0a08"))
	var inner := PackedVector2Array([tip - dir * 5.0, pts[1] * 0.82 + at * 0.18, pts[2] * 0.82 + at * 0.18])
	c.draw_colored_polygon(inner, Station.C_GOLD)
	var font := UiFont.get_font()
	var nm := Loc.t(String(st.row.get("name", "")))
	var tp := at - dir * sz * 1.4 + Vector2(0, 8)
	c.draw_string_outline(font, tp - Vector2(120, 0), nm, HORIZONTAL_ALIGNMENT_CENTER, 240, UiFont.px(22), 6, Color("#0e0a08"))
	c.draw_string(font, tp - Vector2(120, 0), nm, HORIZONTAL_ALIGNMENT_CENTER, 240, UiFont.px(22), Station.C_LINEN)

## Сюжет слоями (design/narrative/story-layers.md §1): at most one scene of
## navi_scenes.json per visit, the first ready one in file order, before the
## NPCs talk (use() waits for it). Its end marks it seen; the save is written.
func _navi_scene() -> void:
	if not is_inside_tree() or world == null:
		plan_visit()
		return
	story = StoryScene.navi_for(world, meta, "base_visit")
	if story == null:
		plan_visit()
		return
	story.finished.connect(func() -> void:
		story = null
		plan_visit()
		_changed())
	world.add_child(story)

## Picks this visit's lines (visit_plan) once and lights the stations that
## have something to say. setup() calls it at once when no navi scene is due,
## else _navi_scene() when the scene finished (review3 logic N2).
func plan_visit() -> void:
	if planned:
		return
	planned = true
	var plan := visit_plan(rules, meta, UnlockFlow.enforce)
	picked = plan.picked
	leads = plan.leads
	for s in stations:
		var id := s.id()
		s.spark = rules.spark(picked.get(id, {})) or not (leads.get(id, []) as Array).is_empty()
	refocus()

## UX-3: which NPCs with news get which mark. While an NPC of `order` has news
## (`news`: id -> true), the first of them gets "focus" (the one «!») and every
## other NPC with news a "dot"; with none of `order` left, each NPC with news
## gets "news". NPCs without news are absent. Pure.
static func news_marks(order: Array, news: Dictionary) -> Dictionary:
	var out := {}
	var first := ""
	for id: Variant in order:
		if bool(news.get(String(id), false)):
			first = String(id)
			break
	for id: String in news:
		if not bool(news[id]):
			continue
		out[id] = ("focus" if id == first else "dot") if first != "" else "news"
	return out

## UX-3: «⟡» shows only after the first `after` visits (`visits` counts this one). Pure.
static func afford_on(visits: int, after: int) -> bool:
	return visits > after

## Re-deals the «!» over the stations by unlock_flow.json base_first_order.
func refocus() -> void:
	var news := {}
	for s in stations:
		if s.spark:
			news[s.id()] = true
	var marks := news_marks(UnlockFlow.table().get("base_first_order", []), news)
	for s in stations:
		s.news_mark = String(marks.get(s.id(), ""))

## The station holding the one «!», null when none.
func focus_station() -> Station:
	for s in stations:
		if s.news_mark == "focus":
			return s
	return null

## Redesign И-3: after `streak` deaths in a row Доля offers «Нить Мокоши»
## (difficulty.json mokosh_offer; MokoshOffer rules). «Вплести нить» switches
## the difficulty to its level through the Game autoload.
func _mokosh_offer() -> void:
	var t := Difficulty.table()
	var r := MokoshOffer.row(t)
	var streak := int(meta.story.get("death_streak", 0))
	var asked := int(meta.story.get("mokosh_asked", 0))
	var cur := Difficulty.normalize(meta.difficulty, t)
	var offer := MokoshOffer.should_offer(streak, asked, cur, String(r.level), int(r.streak)) and _station("dolya") != null
	meta.story["mokosh_asked"] = MokoshOffer.marker_after(streak, asked, offer)
	if not offer or not is_inside_tree():
		return
	await get_tree().create_timer(float(r.delay), false).timeout
	while (screen != null or story != null or _talking) and is_inside_tree():
		await get_tree().process_frame
	if not is_inside_tree():
		return
	var st := _station("dolya")
	var box := DialogueBox.new()
	box.speaker = String(st.row.get("name", "dolya"))
	box.text = Loc.t(String(r.ru))
	box.options = PackedStringArray(r.options)
	box.portrait = NpcPortrait.for_npc("dolya")
	st.set_talking(true)
	var pick := [1]
	box.picked.connect(func(i: int) -> void: pick[0] = i)
	box.closed.connect(func() -> void: st.set_talking(false))
	_show(box)
	await box.closed
	screen = null
	if pick[0] == 0:
		var game := get_node_or_null("/root/Game")
		if game and game.has_method("set_difficulty"):
			game.call("set_difficulty", String(r.level))
		else:
			meta.difficulty = String(r.level)
			Difficulty.current = meta.difficulty
	_changed()

## hero.md 16: after a death streak the hero thanks no one at the gate.
func _streak_line() -> void:
	var streak := int(meta.story.get("death_streak", 0))
	if streak >= 3 and is_inside_tree():
		await get_tree().create_timer(2.0, false).timeout
		hero_say("death_streak")

## Every station row of the yard: base.json `stations` plus the Родовое древо
## (navi_legacy.json `station`, a tree, not an NPC).
static func station_rows() -> Array:
	var out: Array = (Tune.table("base").get("stations", []) as Array).duplicate()
	var oak: Variant = Legacy.table().get("station")
	if oak is Dictionary and not (oak as Dictionary).is_empty():
		out.append(oak)
	return out

## The talk order of base.json with only the NPCs standing in the yard now
## (station_open: not gone for good, and their `needs` met — review logic #4:
## a line of an NPC not yet in the yard was picked and burned, e.g. the
## Пророк's prorok_meet before his station opened). Their lines, ambient ones
## too, are never picked.
static func present(cfg: Dictionary, m: MetaState) -> Array:
	var out: Array = []
	for id: String in cfg.get("order", []):
		var open := true
		for row: Dictionary in cfg.get("stations", []):
			if String(row.get("id", "")) == id and not station_open(row, m):
				open = false
		if open:
			out.append(id)
	return out

## This visit's talk (review2 logic B1/B2), recorded on entry: every NPC in
## the yard gets its pick, a teacher with unlock news too (the news used to
## take the teacher's slot, and Пряха's dolya_first_death, the head of her
## whole lore chain, was lost on the first visit of every player who died in
## run 1); `leads` npc -> [news, lead lines...]: the news is said before the
## picked line (after it when the line is a story head, talk_queue), the lead
## lines (the Пророк's виток laws, window-bound seeds) after it. Only
## the visit is counted and the fresh events burned here: a line is recorded
## as said, with its `sets`, when its box opens (DialogueRules.apply_line in
## use()), so a line of an NPC the player never talks to stays unsaid.
## Returns {picked, leads}.
static func visit_plan(p_rules: DialogueRules, m: MetaState, news_on: bool = true) -> Dictionary:
	var order := present(Tune.table("base"), m)
	var p := p_rules.pick_visit(order, m)
	var ld := p_rules.pick_leads(order, m, p)
	var nw := UnlockFlow.news(m.runs, UnlockFlow.table(), m.story.flags) if news_on else {}
	for teacher: String in nw:
		if not teacher in order:
			continue
		var news := { "id": "unlock_" + String(nw[teacher].id), "ru": String(nw[teacher].line), "priority": 100, "unlock": String(nw[teacher].id) }
		var lst: Array = [news]
		lst.append_array(ld.get(teacher, []))
		ld[teacher] = lst
	p_rules.apply_visit(p, m, false)
	return { "picked": p, "leads": ld }

## The boxes of one use() of an NPC: on the first talk of the visit its
## unlock news, its picked `line`, then its lead lines; a "talk" NPC repeats
## its line on later uses, an NPC with a menu goes straight to the menu. When
## the line is a story head (story_head) it comes before the news (review3
## canon B1: Пряха's first words are not the parry lesson). Pure.
static func talk_queue(leads_of: Array, line: Dictionary, was_heard: bool, kind: String) -> Array:
	var q: Array = []
	var news: Array = leads_of.filter(func(l: Dictionary) -> bool: return l.has("unlock")) if not was_heard else []
	var head := story_head(line)
	if not head:
		q.append_array(news)
	if not line.is_empty() and (not was_heard or kind == "talk"):
		q.append(line)
	if head:
		q.append_array(news)
	if not was_heard:
		q.append_array(leads_of.filter(func(l: Dictionary) -> bool: return not l.has("unlock")))
	return q

## True when `line` opens a story thread and must be said before a teacher's
## news: priority 100 and up, or the event first_death / first_visit. Pure.
static func story_head(line: Dictionary) -> bool:
	if line.is_empty() or line.has("unlock"):
		return false
	var ev := String((line.get("when", {}) as Dictionary).get("event", ""))
	return int(line.get("priority", 0)) >= 100 or ev in ["first_death", "first_visit"]

## The NPC's answer to hero line `hero_id` (review logic #22): the hero bank's
## entry with after == hero_id whose text is a DLG_ key (an NPC line, e.g.
## nv_potap_buckle_reply), not yet said; {} when none. Pure.
static func reply_to(hero_id: String, said: Dictionary) -> Dictionary:
	if hero_id == "":
		return {}
	for l: Dictionary in StoryRules.hero_bank():
		if not String(l.get("text", "")).begins_with("DLG_"):
			continue
		if hero_id in String(l.get("after", "")).split("|") and not said.has("hero:" + String(l.id)):
			return l
	return {}

## The station row with its name for now: base.json `name_after` {flag: name}
## renames the NPC once the flag is set (the last listed flag that holds wins;
## e.g. the Пряха after «Сёстры»). The row itself when nothing applies. Pure.
static func named_row(row: Dictionary, m: MetaState) -> Dictionary:
	var na: Variant = row.get("name_after")
	if not (na is Dictionary) or m == null:
		return row
	var out := row
	var copied := false
	for f: String in (na as Dictionary):
		if (m.story.flags as Dictionary).has(f):
			if not copied:
				out = row.duplicate()
				copied = true
			out["name"] = String(na[f])
	return out

## True when every flag of the row's "gone_flags" is set (an empty list: never).
static func gone(row: Dictionary, m: MetaState) -> bool:
	var fl: Array = row.get("gone_flags", [])
	if m == null or fl.is_empty():
		return false
	for f: String in fl:
		if not m.story.flags.has(f):
			return false
	return true

## True when the station of `row` stands in the yard now: rows with
## "gone_flags" (all set) are gone (Офеня leaves with his daughter after «Деды»,
## story-layers §6.1 step 14); rows with
## "needs": "boss" (Офеня, characters.md 3.3) come after the first boss win,
## "needs": "win" (Пророк, gods-expansion §3.13) after the first clear.
static func station_open(row: Dictionary, m: MetaState) -> bool:
	if gone(row, m):
		return false
	# Найденные NPC (rescue.json): in a real run an NPC met in the runs stands
	# here only once found (or after its fallback_runs).
	if not RescueRules.present(String(row.get("id", "")), m):
		return false
	match String(row.get("needs", "")):
		"boss":
			return m != null and not m.bosses.is_empty()
		"win":
			return m != null and m.wins > 0
	# БС-5: "freed:<boss>" — a Хозяин who comes to the yard after the first defeat
	var need := String(row.get("needs", ""))
	if need.begins_with("freed:"):
		return m != null and (m.story.get("flags", {}) as Dictionary).has(MeetingRules.freed_flag(need.trim_prefix("freed:")))
	return true

## The hero's line after `key` (StoryRules.hero_line), floating over him.
func hero_say(key: String, force: bool = false) -> String:
	var l := StoryRules.hero_line(StoryRules.hero_bank(), key, meta.story.said)
	if l.is_empty() or world == null:
		return ""
	if HeroBark.say(world, String(l.get("ru", "")), force) == null:
		return ""
	StoryRules.note_hero_line(meta, l)
	_hero_said = String(l.get("id", ""))
	return String(l.get("ru", ""))

## Right after the NPC's picked line closed, before its lead lines (review3
## logic N4): a §7 choice (potap_confess, ofenya_confess), or the hero's
## answer and the NPC's reply to it. The hero's lines at the base are forced
## past the bark cooldown (review3 logic N1: a refused one was lost for good,
## the NPC's reply with it).
func _after_line(npc: String, line: Dictionary) -> void:
	var id := String(line.get("id", ""))
	var choice := ""
	var opts: PackedStringArray = []
	var keys: Array = []
	match id:
		"potap_confess":
			choice = "potap_confess"
			opts = ["Простить", "Промолчать"]
			keys = ["forgive", "silent"]
		"ofenya_confess":
			choice = "ofenya_confess"
			opts = ["Сказать заставе", "Сохранить тайну"]
			keys = ["tell", "keep"]
	if choice != "" and not StoryRules.chosen(meta, choice):
		if choice == "ofenya_confess":
			hero_say("ofenya_confess", true)
		var box := DialogueBox.new()
		box.speaker = String(_station(npc).row.get("name", npc))
		box.text = Loc.t(DialogueRules.text_of(line, meta, Tune.table("armor").get("titles", [])))
		box.options = opts
		box.portrait = NpcPortrait.for_npc(npc)
		var st := _station(npc)
		if st:
			st.set_talking(true)
			box.closed.connect(func() -> void: st.set_talking(false))
		var pick := [0]
		box.picked.connect(func(i: int) -> void: pick[0] = i)
		_show(box)
		await box.closed
		screen = null
		StoryRules.choose(meta, choice, String(keys[pick[0]]))
		if choice == "potap_confess":
			hero_say("potap_confess:" + String(keys[pick[0]]), true)
		_changed()
	else:
		_hero_said = ""
		var said := hero_say(id, true)
		if said == "" and String((line.get("when", {}) as Dictionary).get("event", "")) == "first_visit":
			hero_say("first_visit:" + npc, true)
		var reply := reply_to(_hero_said, meta.story.said) if _hero_said != "" else {}
		if not reply.is_empty() and _station(npc) != null:
			StoryRules.note_hero_line(meta, reply)
			await _npc_box(npc, String(reply.get("ru", "")))
			_changed()

## Dresses the hero in the bought armor (or `armor` for a try-on).
func dress_hero(armor: Dictionary = {}) -> void:
	if world and world.player and world.player.visual:
		ShopRules.dress(world.player.visual, armor if not armor.is_empty() else meta.armor, Tune.table("armor"))

## The station the hero stands at, null if none.
func nearest() -> Station:
	if world == null or world.player == null:
		return null
	var reach := float(Tune.table("base").get("reach", 120))
	for s in stations:
		if absf(world.player.position.x - s.position.x) < reach:
			return s
	return null

func _process(_dt: float) -> void:
	if _arrow_ci and is_instance_valid(_arrow_ci):
		_arrow_ci.queue_redraw()

func _physics_process(_dt: float) -> void:
	var n := nearest()
	var marks_cfg: Dictionary = UnlockFlow.table().get("base_marks", {})
	var afford_ok := afford_on(int(meta.story.get("visits", 0)), int(marks_cfg.get("afford_after_visits", 2)))
	for s in stations:
		s.near = s == n
		var sk := station_kind(s.row, meta)
		s.afford = afford_ok and StationMarks.affordable(sk, meta, Tune.table("base"), Tune.table("armor"))  # И-8 «⟡»
		if sk == "dolya" and not s.spark and KudelRules.pending(meta, KudelRules.table()) > 0:
			s.spark = true  # Кудель: a reward waits («!», the one news queue of UX-3)
		if world and world.player:
			s.face = signf(world.player.position.x - s.position.x) if world.player.position.x != s.position.x else 1.0
	if n and screen == null and story == null and not world.player.scripted and Input.is_action_just_pressed(&"interact"):
		use(n.id())

## The kind a station acts as now: its "menu" once that menu is open for `m`
## (Пряха's paid threads after the first Горыныч, design/gdd/dolya-late-threads.md §3.6),
## else its "kind". Pure.
static func station_kind(row: Dictionary, m: MetaState) -> String:
	if String(row.get("menu", "")) == "threads" and m != null:
		# Кудель Пряхи (ТЗ-LO-01 rule 4): once a run is done the Пряха has a menu
		# of «Кудель» and, after the first Горыныч, «Нити».
		if kudel_open(m):
			return "dolya"
		if DolyaThreads.menu_open(m, DolyaThreads.table()):
			return "threads"
	return String(row.get("kind", "talk"))

## True when the Пряха keeps the «Кудель»: after the first run (the first visit
## stays a plain talk, edge 9) and when the table has tasks. Pure.
static func kudel_open(m: MetaState) -> bool:
	return m.runs >= 1 and not KudelRules.tasks(KudelRules.table()).is_empty()

## Uses station `id`: the gate, or the NPC's talk (talk_queue: its unlock
## news, its picked line, then its lead lines) and then its menu.
func use(id: String) -> void:
	if screen != null or story != null or _talking:
		return
	var st := _station(id)
	if st == null:
		return
	if id == "gate":
		gate_used.emit()
		return
	if not planned:
		return
	var line: Dictionary = picked.get(id, {})
	var kind := station_kind(st.row, meta)
	var q := talk_queue(leads.get(id, []), line, heard.has(id), kind)
	if q.is_empty():
		if kind != "talk":
			_open_menu(kind)
		return
	heard[id] = true
	st.spark = false
	refocus()  # UX-3: the «!» moves on to the next in order
	_talk(id, q, kind, line if line in q else q.back())

## Shows the boxes of `q` one after another; each line is recorded as heard
## when its box opens (said, sets, told_). Right after the `main` line's box
## come the §7 choice or the hero's answer with the NPC's reply (_after_line),
## then the rest of the boxes; after any other box the hero may answer at once
## (hero_nv_prorok_v1 after the Пророк's first law). The menu opens after the
## last box.
func _talk(id: String, q: Array, kind: String, main: Dictionary) -> void:
	_talking = true
	for i in q.size():
		var l: Dictionary = q[i]
		rules.apply_line(l, meta)
		await _npc_box(id, DialogueRules.text_of(l, meta, Tune.table("armor").get("titles", [])))
		if not is_inside_tree():
			return
		if l == main:
			await _after_line(id, main)
			if not is_inside_tree():
				return
		else:
			hero_say(String(l.get("id", "")), true)
		await get_tree().process_frame
	_talking = false
	_changed()
	if kind != "talk":
		_open_menu.call_deferred(kind)

## One box of NPC `npc` saying `text`; returns when it closed.
func _npc_box(npc: String, text: String) -> void:
	var st := _station(npc)
	var box := DialogueBox.new()
	box.speaker = String(st.row.get("name", npc)) if st else npc
	box.text = Loc.t(text)
	box.portrait = NpcPortrait.for_npc(npc)
	if st:
		st.set_talking(true)
	_show(box)
	await box.closed
	if st:
		st.set_talking(false)
	screen = null

func _station(id: String) -> Station:
	for s in stations:
		if s.id() == id:
			return s
	return null

func _show(scr: Control) -> void:
	screen = scr
	world.show_screen(scr, 25)
	screen_opened.emit(scr)

func _bank() -> String:
	var parts: PackedStringArray = [Loc.f("Угли %d", [meta.embers])]
	var lg: Variant = meta.extra.get(Legacy.SAVE_KEY)
	if lg is Dictionary:  # Жар-цвет next to the embers once the tree exists
		parts.append("%s %d" % [Loc.t(String((Legacy.table().get("currency", {}) as Dictionary).get("name", "Жар-цвет"))), int((lg as Dictionary).get("fern", 0))])
	var late: Array = (Tune.table("base").get("late_trade", {}) as Dictionary).get("ids", [])
	var full := parts.duplicate()
	var short := parts.duplicate()
	for k: String in meta.res:
		if k in late and int(meta.res[k]) == 0:
			continue  # cinder / gold only once the player has some (UX-2: no unseen systems)
		full.append("%s %d" % [Loc.t(RunDirector.res_name(k)), int(meta.res[k])])
		short.append("%s %d" % [Loc.t(res_short(k)), int(meta.res[k])])
	# Seven currencies at once overflow the menu width (LD-5): short names then.
	var line := "   ".join(full)
	return line if line.length() <= BANK_MAX_CHARS else "  ".join(short)

## Bank line length that still fits the ShopScreen width at its font size.
const BANK_MAX_CHARS: int = 95

## Short display name of a resource (locations.json res_short), else res_name.
static func res_short(k: String) -> String:
	for id: String in Tune.table("locations"):
		var row: Variant = Tune.table("locations")[id]
		if row is Dictionary and String(row.get("res", "")) == k and String(row.get("res_short", "")) != "":
			return String(row.res_short)
	return RunDirector.res_name(k)

func _open_menu(kind: String) -> void:
	if kind == "prophet":
		# fix-plan P1-9: the Пророк keeps the Пепел vows; his gods list is row 0.
		var at := Ash.table()
		var vids := Ash.order(at)
		var ps0 := ShopScreen.new()
		ps0.bank_fn = func() -> String: return _ash_line(at)
		ps0.title = "Пророк — Пепел и боги"
		ps0.rows_fn = func() -> Array:
			var r := _ash_rows(at, vids)
			r.append(navi_row(meta, Navi.table()))  # Витки Нави: the last row before «Уйти»
			return r
		ps0.pick_fn = func(i: int) -> void:
			if i == 0:
				ps0.close()
				_open_menu.call_deferred("gods")
				return
			if i == vids.size() + 1:
				ps0.close()
				_open_menu.call_deferred("navi")
				return
			Ash.pick(meta, vids[i - 1], at)
			Ash.vows = (meta.story.get("vows", {}) as Dictionary).duplicate()
			_changed()
		ps0.closed.connect(func() -> void: screen = null)
		_show(ps0)
		return
	if kind == "navi":
		var nt := Navi.table()
		var nv := ShopScreen.new()
		nv.title = "Пророк — Виток Нави"
		nv.bank_fn = func() -> String: return navi_bank(meta, nt)
		nv.rows_fn = func() -> Array: return navi_rows(meta, nt)
		nv.sel = Navi.picked(meta)
		nv.pick_fn = func(i: int) -> void:
			var game := get_node_or_null("/root/Game")
			if game and game.has_method("pick_navi"):
				game.call("pick_navi", i)
			else:
				Navi.pick(meta, i)
				Navi.level = Navi.picked(meta)
			nv.status = ""
			_changed()
		nv.closed.connect(func() -> void: screen = null)
		_show(nv)
		return
	if kind == "legacy":
		var lt := Legacy.table()
		var br: Array = lt.get("branches", [])
		var ls := ShopScreen.new()
		ls.title = String((lt.get("station", {}) as Dictionary).get("name", "Родовое древо"))
		ls.bank_fn = func() -> String: return legacy_bank(meta, lt)
		ls.rows_fn = func() -> Array: return legacy_branch_rows(meta, lt)
		ls.pick_fn = func(i: int) -> void:
			ls.close()
			_open_menu.call_deferred("legacy:" + String((br[i] as Dictionary).id))
		ls.closed.connect(func() -> void: screen = null)
		_show(ls)
		return
	if kind.begins_with("legacy:"):
		var lt := Legacy.table()
		var bid := kind.trim_prefix("legacy:")
		var ns: Array = Legacy.branch_nodes(bid, lt)
		var ln := ShopScreen.new()
		var bname := bid
		for b: Dictionary in lt.get("branches", []):
			if String(b.id) == bid:
				bname = String(b.name)
		ln.title = "%s — %s" % [String((lt.get("station", {}) as Dictionary).get("name", "Родовое древо")), bname]
		ln.bank_fn = func() -> String: return legacy_bank(meta, lt)
		ln.rows_fn = func() -> Array: return legacy_node_rows(meta, lt, ns)
		ln.alt_hint = "T / X — погасить или зажечь узел"
		ln.pick_fn = func(i: int) -> void:
			var id := String((ns[i] as Dictionary).id)
			if Legacy.block(meta, id, lt) == "":
				Legacy.buy(meta, id, lt)
			else:
				Legacy.toggle(meta, id)
			_legacy_changed()
		ln.alt_fn = func(i: int) -> void:
			if i < ns.size():
				Legacy.toggle(meta, String((ns[i] as Dictionary).id))
				_legacy_changed()
		ln.closed.connect(func() -> void:
			screen = null
			_open_menu.call_deferred("legacy"))
		_show(ln)
		return
	if kind == "codex":
		var cx := CodexScreen.new()
		cx.meta = meta
		cx.closed.connect(func() -> void: screen = null)
		_show(cx)
		return
	if kind == "gods":
		var ps := ProphetScreen.new()
		ps.meta = meta
		ps.min_on = int(Tune.f("gods_min_on"))
		ps.toggle_fn = func(g: String) -> bool: return ProphetRules.toggle(meta, Tune.table("gods"), g, ps.min_on)
		ps.changed.connect(_changed)
		ps.closed.connect(func() -> void: screen = null)
		_show(ps)
		return
	if kind == "threads":
		_open_threads(0)
		return
	if kind == "dolya":
		_open_dolya(0)
		return
	var scr := ShopScreen.new()
	scr.bank_fn = _bank
	match kind:
		"armor":
			var cfg := Tune.table("armor")
			var slots: Array = (cfg.slots as Dictionary).keys()
			scr.title = "Кузнец Потап — Доспех   (звание: %s)" % _title()
			scr.rows_fn = func() -> Array: return _armor_rows(cfg, slots)
			scr.pick_fn = func(i: int) -> void:
				if _spend("armor", slots, String(slots[i]), func() -> bool: return ShopRules.buy_armor(meta, slots[i], cfg)):
					scr.title = "Кузнец Потап — Доспех   (звание: %s)" % _title()
					dress_hero()
					_changed()
			scr.hovered.connect(func(i: int) -> void:
				var a := meta.armor.duplicate()
				if i < slots.size() and int(a[slots[i]]) < int(cfg.max_tier):
					a[slots[i]] = int(a[slots[i]]) + 1
				dress_hero(a))
			scr.closed.connect(func() -> void: dress_hero())
			# fix-plan P1-6: the last row before «Уйти» opens Потап's weapon rack.
			var base_rows := scr.rows_fn
			scr.rows_fn = func() -> Array:
				var r: Array = base_rows.call()
				r.append({ "text": "Оружейная Потапа", "sub": "купить оружие на старт: купленное за ресурсы начинает выпадать в забегах; перекованное выпадает и так", "enabled": true })
				return r
			var armor_pick := scr.pick_fn
			scr.pick_fn = func(i: int) -> void:
				if i < slots.size():
					armor_pick.call(i)
				else:
					scr.close()
					_open_menu.call_deferred("arms")
		"arms":
			var ids := weapon_ids()
			scr.title = "Кузнец Потап — Оружие"
			scr.rows_fn = func() -> Array: return _weapon_rows(ids)
			scr.pick_fn = func(i: int) -> void:
				var it: Dictionary = ids[i]
				var wt := Tune.table("subweapons" if it.sub else "weapons")
				var what := "forge" if ShopRules.is_late(wt.get(String(it.id), {})) else "weapon"
				if _spend(what, ids.map(func(x: Dictionary) -> String: return String(x.id)), String(it.id),
						func() -> bool: return ShopRules.buy_weapon(meta, String(it.id), bool(it.sub), wt, ShopRules.forge_cfg(Tune.table("base")))):
					_changed()
		"trade":
			var cfg: Dictionary = Tune.table("base").get("trade", {})
			var pairs := trade_offers(meta, cfg, Tune.table("base").get("late_trade", {}))
			var rt := RansomRules.table()
			scr.title = "Офеня — мена"
			scr.rows_fn = func() -> Array:
				var r := _trade_rows(pairs)
				if RansomRules.open(meta, rt):  # ransom-captives.md §3.2: always the last row
					r.append({ "text": "Выкуп полонян", "sub": "Кощеево злато за имя: выкуплено %d из %d" % [RansomRules.count(meta), RansomRules.ids(rt).size()], "enabled": true })
				return r
			scr.pick_fn = func(i: int) -> void:
				if i == pairs.size() and RansomRules.open(meta, rt):
					scr.close()
					_open_menu.call_deferred("ransom")
					return
				if i < pairs.size() and _spend("trade", pairs.map(func(p: Array) -> String: return "%s>%s" % [p[0], p[1]]), "%s>%s" % [pairs[i][0], pairs[i][1]],
						func() -> bool: return ShopRules.trade(meta, String(pairs[i][0]), String(pairs[i][1]), pairs[i][2])):
					_changed()
		"ransom":
			var rt := RansomRules.table()
			var rids := RansomRules.ids(rt)
			scr.title = "Офеня — выкуп полонян"
			scr.rows_fn = func() -> Array: return ransom_rows(meta, rt)
			scr.pick_fn = func(i: int) -> void:
				if i >= rids.size():
					return
				var why := RansomRules.block(meta, rids[i], rt)
				if why != "":
					if why == "gold":
						scr.status = "Не хватает злата"
					return
				if not _spend("ransom", rids, rids[i], func() -> bool: return RansomRules.pay(meta, rids[i], rt)):
					return
				_changed()  # saved before the scene (§3.6 step 5)
				scr.close()
				screen = null
				_ransom_scene(rids[i])
		"amulet":
			var base := Tune.table("base")
			var ids: Array = (base.amulets as Dictionary).keys()
			scr.title = "Ведунья Сова — Обереги"
			scr.rows_fn = func() -> Array:
				var r := _amulet_rows(base, ids)
				r.append({ "text": "Летопись Нави", "sub": "боги, нечисть, места, грамоты и нити, что ты нашёл", "enabled": true })
				r.append({ "text": "Гостинцы", "sub": "дары жителей за поручения: один возьми с собой в Навь", "enabled": true })  # С-11
				return r
			scr.pick_fn = func(i: int) -> void:
				if i > ids.size():
					scr.close()
					_open_menu.call_deferred("gifts")
				elif i >= ids.size():
					scr.close()
					_open_menu.call_deferred("codex")
				elif ShopRules.take_amulet(meta, ids[i], base):
					_changed()
		"gifts":
			var gt := GiftRules.table()
			var gids := GiftRules.visible_ids(meta, gt)
			scr.title = "Гостинцы — один бери с собой"
			scr.rows_fn = func() -> Array: return gift_rows(meta, gt)
			scr.pick_fn = func(i: int) -> void:
				if i < gids.size() and GiftRules.choose(meta, gids[i], gt):
					_changed()
		"kapishe":
			var base := Tune.table("base")
			var ids: Array = (base.kapishe as Dictionary).keys()
			scr.title = "Капище Рода — правила забега"
			var off: Dictionary = base.get("offering", {})
			var pays := offering_pays(meta, off)
			# Узелок в дорогу (ТЗ-ED-01): after the first win, just above the Подношение.
			var rp := RoadPack.table()
			var pack := 1 if RoadPack.open(meta) and not rp.is_empty() else 0
			# Сердечная треба (ТЗ-ED-03): right after the Узелок, same gate.
			var tb := HeartTreba.table()
			var treba := 1 if HeartTreba.open(meta) and not tb.is_empty() else 0
			scr.rows_fn = func() -> Array:
				var r := _up_rows(base, ids)
				if pack > 0:
					r.append(RoadPack.kapishe_row(meta, rp))
				if treba > 0:
					r.append(HeartTreba.kapishe_row(meta, tb))
				for res: String in pays:
					r.append(_offering_row(off, res))
				return r
			scr.pick_fn = func(i: int) -> void:
				if pack > 0 and i == ids.size():
					scr.close()
					_open_road_pack.call_deferred(0)
				elif treba > 0 and i == ids.size() + pack:
					scr.close()
					_open_treba.call_deferred(0)
				elif i >= ids.size():
					var j := i - ids.size() - pack - treba
					if j < pays.size() and _spend("offering", pays, pays[j], func() -> bool: return ShopRules.make_offering(meta, off, pays[j])):
						_changed()
				elif _spend("kapishe", ids, String(ids[i]), func() -> bool: return ShopRules.buy_up(meta, ids[i], base)):
					_changed()
	scr.closed.connect(func() -> void: screen = null)
	_show(scr)

## Runs one base spend `act` (-> bool) and, when it went through, emits
## Events.picked (Тема 3 / AN-01 `pick`) with what left the bank. Returns its result.
func _spend(what: String, offered: Array, taken: String, act: Callable) -> bool:
	var e0 := meta.embers
	var r0 := meta.res.duplicate()
	var ok := bool(act.call())
	if ok:
		var ids: Array = offered.map(func(x: Variant) -> String: return String(x))
		Events.picked.emit(what, ids, taken, ShopRules.spent(e0, r0, meta))
	return ok

## The «Узелок в дорогу» submenu (ТЗ-ED-01) with row `sel` highlighted: a
## bundle is packed (a packed other one refunded first), the packed one is
## taken out (embers back). Esc goes back to the Капище.
func _open_road_pack(sel: int) -> void:
	var rp := RoadPack.table()
	var ids := RoadPack.ids(rp)
	var scr := ShopScreen.new()
	scr.title = Loc.f("%s — один на забег", [String(rp.get("name", "Узелок в дорогу"))])
	scr.bank_fn = func() -> String: return Loc.f("Угли %d · цена — доля углей последних забегов", [meta.embers])
	scr.rows_fn = func() -> Array: return RoadPack.rows(meta, rp)
	scr.sel = sel
	scr.pick_fn = func(i: int) -> void:
		if i >= ids.size():
			return
		if RoadPack.packed(meta) == ids[i]:
			RoadPack.refund(meta)
			_changed()
		elif _spend("road_pack", ids, ids[i], func() -> bool: return RoadPack.buy(meta, ids[i], rp)):
			_changed()
	scr.closed.connect(func() -> void: screen = null)
	_show(scr)

## The «Сердечная треба» submenu (ТЗ-ED-03) with row `sel` highlighted: an
## unlit treba is lit (hearts paid), a lit one is put out (the last step back).
## Esc goes back to the Капище.
func _open_treba(sel: int) -> void:
	var tb := HeartTreba.table()
	var ids := HeartTreba.ids(tb)
	var scr := ShopScreen.new()
	scr.title = Loc.f("%s — на один забег", [String(tb.get("name", "Сердечная треба"))])
	scr.bank_fn = func() -> String: return Loc.f("Сердца %d · каждая следующая треба на сердце дороже", [int(meta.res.get(HeartTreba.res(tb), 0))])
	scr.rows_fn = func() -> Array: return HeartTreba.rows(meta, tb)
	scr.sel = sel
	scr.pick_fn = func(i: int) -> void:
		if i >= ids.size():
			return
		if (HeartTreba.state(meta, tb).lit as Array).has(ids[i]):
			HeartTreba.unlight(meta, ids[i], tb)
			_changed()
		elif _spend("treba", ids, ids[i], func() -> bool: return HeartTreba.light(meta, ids[i], tb)):
			_changed()
	scr.closed.connect(func() -> void: screen = null)
	_show(scr)

## The Пряха's menu (ТЗ-LO-01 rule 4): «Кудель», then «Нити» once they open.
func _open_dolya(sel: int) -> void:
	var kt := KudelRules.table()
	var threads := DolyaThreads.menu_open(meta, DolyaThreads.table())
	var st := _station("dolya")
	var scr := ShopScreen.new()
	scr.title = String(named_row(st.row, meta).get("name", "Пряха") if st else "Пряха")
	scr.bank_fn = _bank
	scr.rows_fn = func() -> Array:
		var n := KudelRules.pending(meta, kt)
		var r: Array = [{ "text": "Кудель", "sub": Loc.f("ждут награды: %d", [n]) if n > 0 else "задания Пряхи и награды за них", "enabled": true, "taken": n > 0 }]
		if threads:
			r.append({ "text": "Нити", "sub": "Пряха спрядёт за дар", "enabled": true })
		return r
	scr.sel = sel
	scr.pick_fn = func(i: int) -> void:
		if i == 0:
			scr.close()
			_open_kudel.call_deferred(0)
		elif i == 1 and threads:
			scr.close()
			_open_threads.call_deferred(0)
	scr.closed.connect(func() -> void: screen = null)
	_show(scr)

## The «Кудель» list (ТЗ-LO-01): done tasks on top with «Забрать»; a pick takes
## the reward (a Пряха word plays as a box, the menu opens again after it).
func _open_kudel(sel: int) -> void:
	var kt := KudelRules.table()
	var body := KudelRules.body_of(meta.weapon)
	var scr := ShopScreen.new()
	scr.title = "Кудель Пряхи"
	scr.bank_fn = func() -> String:
		var s := KudelRules.state(meta)
		return Loc.f("Взято наград: %d из %d · угли %d   Жар-цвет %d", [(s.claimed as Dictionary).size(), KudelRules.tasks(kt).size(), meta.embers, Legacy.fern(meta)])
	scr.rows_fn = func() -> Array: return KudelRules.rows(meta, kt, body)
	scr.sel = sel
	scr.pick_fn = func(i: int) -> void:
		var list := KudelRules.shown(meta, kt, body)
		if i >= list.size():
			return
		var id := String((list[i] as Dictionary).get("id", ""))
		var got := KudelRules.claim(meta, id, kt)
		if got.is_empty():
			return
		Events.picked.emit("kudel", list.map(func(x: Dictionary) -> String: return String(x.get("id", ""))), id, {})
		_changed()
		print("[base] kudel claimed %s: %s" % [id, got])
		scr.status = Loc.f("Забрано: %s", [KudelRules.reward_text(got, kt)])
		if String(got.get("type", "")) == "line" and String(got.get("text", "")) != "":
			scr.close()
			_kudel_word.call_deferred(String(got.text), i)
	scr.closed.connect(func() -> void: screen = null)
	_show(scr)

## The Пряха says a «Кудель» word (reward type line), then the list opens again.
func _kudel_word(text: String, sel: int) -> void:
	var box := DialogueBox.new()
	box.speaker = String(named_row(_station("dolya").row, meta).get("name", "Пряха")) if _station("dolya") else "Пряха"
	box.text = text
	box.closed.connect(func() -> void:
		screen = null
		_open_kudel.call_deferred(sel))
	_show(box)

## The Пряха's «Нити» menu (dolya-late-threads.md §3.7) with row `sel`
## highlighted: a bought thread replays its scene, an open affordable one is
## bought (saved before the scene) and played; the menu opens again after.
func _open_threads(sel: int) -> void:
	var t := DolyaThreads.table()
	var st := _station("dolya")
	var scr := ShopScreen.new()
	scr.title = "%s — Нити" % String(named_row(st.row, meta).get("name", "Пряха") if st else "Пряха")
	scr.bank_fn = func() -> String: return threads_bank(meta, t)
	scr.rows_fn = func() -> Array: return DolyaThreads.rows(meta, t)
	scr.sel = sel
	scr.pick_fn = func(i: int) -> void:
		var list := DolyaThreads.shown(meta, t)
		if i >= list.size():
			return
		var id := String((list[i] as Dictionary).get("id", ""))
		if DolyaThreads.bought(meta, id) or _spend("thread", list.map(func(x: Dictionary) -> String: return String(x.get("id", ""))), id,
				func() -> bool: return DolyaThreads.buy(meta, id, t)):
			_changed()
			scr.close()
			_play_thread.call_deferred(id, i)
	scr.closed.connect(func() -> void: screen = null)
	_show(scr)

## The bank line of the «Нити» menu: embers and cinder, plus gold once a
## Кощеево царство thread shows (zeros are shown: they are the goal here). Pure.
static func threads_bank(m: MetaState, t: Dictionary) -> String:
	var line := "Угли %d   калёный камень %d" % [m.embers, int(m.res.get("cinder", 0))]
	for th: Dictionary in DolyaThreads.shown(m, t):
		if String(DolyaThreads.place(th, t).get("res", "")) == "gold":
			return line + "   Кощеево злато %d" % int(m.res.get("gold", 0))
	return line

## Plays paid thread `id` (§3.8): the Пряха's boxes, then the hero's line as a
## bark held for a moment, then the «Нити» menu again on row `sel`. The lines
## are not written to story.said: the scene can be replayed.
func _play_thread(id: String, sel: int) -> void:
	var th := DolyaThreads.find(id, DolyaThreads.table())
	if th.is_empty() or not is_inside_tree():
		return
	_talking = true
	var hero: Dictionary = {}
	for l: Dictionary in DolyaThreads.lines_of(meta, th):
		if String(l.get("who", "")) == "hero":
			hero = l
			continue
		await _npc_box("dolya", Loc.key(String(l.get("text", "")), String(l.get("ru", ""))))
		if not is_inside_tree():
			return
	if not hero.is_empty():
		HeroBark.say(world, Loc.key(String(hero.get("text", "")), String(hero.get("ru", ""))), true)
		await get_tree().create_timer(float(Tune.data.get("hero_bark_hold", 2.0)), false).timeout
		if not is_inside_tree():
			return
	_talking = false
	_open_threads.call_deferred(sel)

## The scene of a ransomed captive over the yard (ransom-captives.md §3.6
## step 7): like _navi_scene() but without plan_visit (the visit is planned).
func _ransom_scene(id: String) -> void:
	if world == null or not is_inside_tree():
		return
	story = StoryScene.navi(world, meta, RansomRules.scene_id(id))
	story.finished.connect(func() -> void:
		story = null
		_changed())
	world.add_child(story)

## The «Офеня — выкуп полонян» rows (§3.5), one per captive in file order. Pure.
static func ransom_rows(meta: MetaState, t: Dictionary) -> Array:
	var gt := GiftRules.table()
	var p := RansomRules.price(meta, t)
	var gold := int(meta.res.get("gold", 0))
	var out: Array = []
	for id in RansomRules.ids(t):
		var c := RansomRules.captive(id, t)
		var gname := String(GiftRules.row(String(c.get("gift", "")), gt).get("name", ""))
		if RansomRules.done(meta, id):
			out.append({ "text": "%s — выкуплен" % String(c.get("name", id)), "sub": "ушёл к мосту · Гостинец «%s» у Совы" % gname, "enabled": false, "note": "" })
		else:
			var ok := p >= 0 and gold >= p
			out.append({ "text": "%s — %s" % [String(c.get("name", id)), String(c.get("who", ""))],
				"sub": "Гостинец: %s · отдать: Кощеево злато %d" % [gname, p], "enabled": ok,
				"note": "" if ok else "Не хватает злата: есть %d из %d" % [gold, p] })
	return out

## С-11: the Гостинцы menu rows: an earned gift can be taken (the carried one
## is marked), the others show their errand and progress. Pure over `meta`.
static func gift_rows(meta: MetaState, gt: Dictionary) -> Array:
	var names: Dictionary = Tune.table("dialogue").get("names", {})
	var have := GiftRules.carried(meta, gt)
	var out: Array = []
	for id in GiftRules.visible_ids(meta, gt):
		var r := GiftRules.row(id, gt)
		var who := String(names.get(String(r.get("giver", "")), r.get("giver", "")))
		if GiftRules.earned(meta, id, gt):
			out.append({ "text": "%s%s — от: %s" % ["[с собой] " if id == have else "", String(r.get("name", id)), who],
				"sub": "%s Растёт с каждыми %d комнатами забега." % [String(r.get("desc", "")), int(GiftRules.cfg(gt).get("rooms_per_level", 4))],
				"enabled": true })
		else:
			var pr := GiftRules.progress(meta, id, gt)
			out.append({ "text": "%s — поручение: %s" % [String(r.get("name", id)), who],
				"sub": "%s (%d/%d)" % [String((r.get("errand", {}) as Dictionary).get("text", "")), pr[0], pr[1]], "enabled": false })
	return out

func _title() -> String:
	var titles: Array = Tune.table("armor").get("titles", [])
	return String(titles[DialogueRules.title_of(meta.armor)])

func _armor_rows(cfg: Dictionary, slots: Array) -> Array:
	var out: Array = []
	for s: String in slots:
		var row: Dictionary = cfg.slots[s]
		var t := int(meta.armor.get(s, 0))
		var looks: Array = row.looks
		var block := ShopRules.armor_block(meta, s, cfg)
		var next := "" if t >= int(cfg.max_tier) else Loc.f(" → %s (ярус %d)", [String(looks[t + 1]), t + 1])
		var price := "" if t >= int(cfg.max_tier) else ShopRules.cost_text(ShopRules.armor_price(s, t + 1, cfg))
		out.append({ "text": "%s: %s%s" % [Loc.t(String(row.name)), Loc.t(String(looks[t])), next],
			"sub": "%s · %s" % [Loc.t(String(row.bonus)), price] if price != "" else Loc.t(String(row.bonus)),
			"enabled": block == "", "note": block })
	return out

func _amulet_rows(base: Dictionary, ids: Array) -> Array:
	var out: Array = []
	for id: String in ids:
		var owned: bool = meta.lanterns.has(id) or (ShopRules.amulet_price(id, base).res as Dictionary).is_empty()
		var cost := ShopRules.amulet_price(id, base)
		var nm := Loc.t(String(Tune.table("amulets").get(id, {}).get("name", id)))
		var sub := Loc.t("надет") if meta.lantern == id else (Loc.t("куплен — надеть") if owned else ShopRules.cost_text(cost))
		var ok: bool = owned or ShopRules.can_pay(meta, cost)
		out.append({ "text": nm, "sub": sub, "enabled": ok, "note": "" if ok else "Не хватает" })
	return out

func _up_rows(base: Dictionary, ids: Array) -> Array:
	var out: Array = []
	for id: String in ids:
		var row: Dictionary = base.kapishe[id]
		var p := ShopRules.up_price(meta, id, base)
		var lvl := int(meta.up.get(id, 0))
		var sub := "%s · %s" % [Loc.t(String(row.text)), Loc.f("ур. %d/%d", [lvl, (row.prices as Array).size()])]
		var note := "Уже на максимуме" if p < 0 else ("" if meta.embers >= p else "Не хватает углей")
		if p >= 0:
			sub += " · " + Loc.f("угли %d", [p])
		out.append({ "text": String(row.name), "sub": sub, "enabled": note == "", "note": note })
	return out

## Weapons Потап sells, mains then secondaries, cheapest first: [{id, sub}].
static func weapon_ids() -> Array:
	var out: Array = []
	for t: String in ["weapons", "subweapons"]:
		var rows: Dictionary = Tune.table(t)
		var ids: Array = []
		for id: String in rows:
			if not id.begins_with("_") and rows[id] is Dictionary and (not (rows[id].get("price", {}) as Dictionary).is_empty() or ShopRules.is_late(rows[id])):
				ids.append(id)
		ids.sort_custom(func(a: String, b: String) -> bool:
			return _price_sum(rows[a]) < _price_sum(rows[b]) or (_price_sum(rows[a]) == _price_sum(rows[b]) and a < b))
		for id: String in ids:
			out.append({ "id": id, "sub": t == "subweapons", "late": ShopRules.is_late(rows[id]) })
	return out

## Sort weight of a row's acting price (late-weapons-prices.md F2): `price`, else
## `late_price`; each key × forge.sort_w (cores 10, cinder 2, gold 3), others 1.
static func _price_sum(row: Dictionary) -> int:
	var p: Dictionary = row.get("price", {})
	if p.is_empty() and ShopRules.is_late(row):
		p = row.late_price
	var w: Dictionary = ShopRules.forge_cfg(Tune.table("base")).get("sort_w", {})
	var n := 0
	for k: String in p:
		n += int(p[k]) * int(w.get(k, 1))
	return n

const RAR_WORD := { "r": "редкое", "e": "эпическое", "l": "легендарное" }

func _weapon_rows(ids: Array) -> Array:
	var out: Array = []
	var forge := ShopRules.forge_cfg(Tune.table("base"))
	for it: Dictionary in ids:
		var t := "subweapons" if it.sub else "weapons"
		var row: Dictionary = Tune.table(t)[it.id]
		var owned: bool = (meta.subs if it.sub else meta.weapons).get(it.id, false)
		if bool(it.get("late", false)):
			out.append(forge_row(meta, String(it.id), bool(it.sub), row, forge, owned))
			continue
		var cost := ShopRules.weapon_price(row)
		var worn: bool = (meta.sub if it.sub else meta.weapon) == it.id
		var state := (Loc.t("в руках на старте") + (Loc.t(" — снять") if it.sub else "")) if worn else (Loc.t("куплено — взять на старт") if owned else "")
		var ok: bool = owned or ShopRules.can_pay(meta, cost)
		# UX review 2026-11-29: the price sits right of the name, each currency
		# marked as there / short (ShopScreen draws `price`).
		out.append({ "text": "%s%s" % [Loc.t(String(row.get("name", it.id))), Loc.t("  (доп.)") if it.sub else ""],
			"sub": (Loc.t("Своя связка · ") if row.get("moves") is Dictionary else "") + Loc.t(String(row.get("tip", ""))) + ((" · " + state) if state != "" else ""), "enabled": ok, "note": "" if ok else "Не хватает",
			"price": [] if owned else ShopRules.price_parts(meta, cost), "owned": owned })
	return out

## One Перековка row of the rack (late-weapons-prices.md §3.9): an unfound kind
## hides its name («??? — легендарное»), a boss gate shows «Сначала одолей: …»,
## a bought kind is taken to the start for free. Pure over `m`.
static func forge_row(m: MetaState, id: String, sub: bool, row: Dictionary, forge: Dictionary, owned: bool) -> Dictionary:
	var dop := "  (доп.)" if sub else ""
	var cost := ShopRules.late_price(row)
	var sq := int(forge.get("start_q_max", 1))
	var start := " · на старте ★" if sq == 1 else " · на старте до " + "★".repeat(sq)
	var s := "Перековка · " + ("Своя связка · " if row.get("moves") is Dictionary else "") + String(row.get("tip", "")) + start
	if owned:
		var worn := (m.sub if sub else m.weapon) == id
		var st := (" · в руках на старте" + (" — снять" if sub else "")) if worn else " · куплено — взять на старт"
		return { "text": String(row.get("name", id)) + dop, "sub": s + st, "enabled": true, "note": "", "price": [], "owned": true }
	var block := ShopRules.late_block(m, id, row, forge)
	if block == "Сначала найди в забеге":
		return { "text": "??? — " + String(RAR_WORD.get(String(row.get("rar", "r")), "")) + dop,
			"sub": "Перековка · найди такое оружие в забеге — Потап скуёт его по образцу", "enabled": false,
			"note": block, "price": ShopRules.price_parts(m, cost), "owned": false }
	if block != "":
		return { "text": String(row.get("name", id)) + dop, "sub": s, "enabled": false, "note": block,
			"price": ShopRules.price_parts(m, cost), "owned": false }
	var ok := ShopRules.can_pay(m, cost)
	return { "text": String(row.get("name", id)) + dop, "sub": s, "enabled": ok, "note": "" if ok else "Не хватает",
		"price": ShopRules.price_parts(m, cost), "owned": false }

## Офеня's barter pairs [from, to] over cfg.ids.
static func trade_pairs(cfg: Dictionary) -> Array:
	var out: Array = []
	for a: String in cfg.get("ids", []):
		for b: String in cfg.get("ids", []):
			if a != b:
				out.append([a, b])
	return out

## Офеня's offers [from, to, cfg]: the barter pairs of `cfg`, then (LD-5) the
## late resources of `late` (cinder, gold) into each of cfg.ids, listed only
## for a late resource the bank holds when the menu opens.
static func trade_offers(meta: MetaState, cfg: Dictionary, late: Dictionary) -> Array:
	var out: Array = []
	for p: Array in trade_pairs(cfg):
		out.append([p[0], p[1], cfg])
	if late.is_empty():
		return out
	var lc := late.duplicate()
	lc["from"] = late.get("ids", [])
	lc["ids"] = cfg.get("ids", [])  # into base resources only: no cinder <-> gold
	for a: String in late.get("ids", []):
		if int(meta.res.get(a, 0)) <= 0:
			continue
		for b: String in cfg.get("ids", []):
			out.append([a, b, lc])
	return out

func _trade_rows(pairs: Array) -> Array:
	var out: Array = []
	for p: Array in pairs:
		var cfg: Dictionary = p[2]
		var cost := { "embers": int(cfg.get("embers", 60)), "res": { p[0]: int(cfg.get("give", 3)) } }
		var ok := ShopRules.can_pay(meta, cost)
		out.append({ "text": "%s → %s 1" % [Loc.t(RunDirector.res_name(p[0])), Loc.t(RunDirector.res_name(p[1]))],
			"sub": Loc.f("отдать: %s", [ShopRules.cost_text(cost)]), "enabled": ok, "note": "" if ok else "Не хватает" })
	return out

## How the Подношение can be paid: "embers", then each `off.alt` resource
## (cinder, gold) the bank holds when the menu opens. [] without an offering.
static func offering_pays(m: MetaState, off: Dictionary) -> Array[String]:
	var out: Array[String] = []
	if off.is_empty():
		return out
	out.append("embers")
	for k: String in off.get("alt", {}):
		if int(m.res.get(k, 0)) > 0:
			out.append(k)
	return out

func _offering_row(off: Dictionary, res: String = "embers") -> Dictionary:
	if res != "embers":
		return _offering_alt_row(off, res)
	var n := int(meta.up.get("offer", 0))
	var p := ShopRules.offering_price(n, off)
	var b := ShopRules.offering_bonus(n, off)
	var nb := ShopRules.offering_bonus(n + 1, off)
	if ShopRules.offering_full(n, off):
		return _offering_full_row(off, n, b)
	var sub := Loc.f("углей из забега в банк +%d%%", [roundi(b * 100.0)])
	sub += " → +%d%%" % roundi(nb * 100.0)
	sub += Loc.f(" · подношений %d · угли %d", [n, p])
	return { "text": Loc.t(String(off.get("name", "Подношение Роду"))), "sub": sub, "enabled": meta.embers >= p, "note": "" if meta.embers >= p else "Не хватает углей" }

## The Подношение at its cap (ТЗ-ED-01): closed, «Род доволен».
func _offering_full_row(off: Dictionary, n: int, b: float) -> Dictionary:
	return { "text": String(off.get("name", "Подношение Роду")), "sub": Loc.f("углей из забега в банк +%d%% · подношений %d", [roundi(b * 100.0), n]),
		"enabled": false, "note": String(off.get("full", "Род доволен")) }

## The Подношение paid in a late resource (cinder / gold): same ladder and bonus.
func _offering_alt_row(off: Dictionary, res: String) -> Dictionary:
	var n := int(meta.up.get("offer", 0))
	var cost := ShopRules.offering_cost(meta, off, res)
	var ok := ShopRules.can_pay(meta, cost)
	var b := ShopRules.offering_bonus(n, off)
	var nb := ShopRules.offering_bonus(n + 1, off)
	if ShopRules.offering_full(n, off):
		return _offering_full_row(off, n, b)
	var sub := "углей из забега в банк +%d%%" % roundi(b * 100.0)
	sub += " → +%d%%" % roundi(nb * 100.0)
	sub += " · отдать: " + ShopRules.cost_text(cost)
	return { "text": "%s — %s" % [String(off.get("name", "Подношение Роду")), RunDirector.res_name(res)], "sub": sub, "enabled": ok, "note": "" if ok else "Не хватает" }

## «Пепел 4 из 6 · углей ×1.4» for the Пророк's bank line.
func _ash_line(at: Dictionary) -> String:
	var v: Dictionary = meta.story.get("vows", {})
	var line := Loc.f("Пепел %d из %d · угли в забеге ×%.1f · лучшая победа: Пепел %d", [Ash.points_of(v, at), Ash.cap(meta.wins, at, meta.bosses_beaten()),
		Ash.embers_of(v, at), int(meta.story.get("ash_best", 0))])
	# Кудель Пряхи (ТЗ-LO-01): the best Пепел won with the weapon in hand.
	var body := KudelRules.body_of(meta.weapon)
	var bname := String(((KudelRules.table().get("bodies", {}) as Dictionary).get(body, {}) as Dictionary).get("name", ""))
	if bname != "":
		line += Loc.f(" · %s: Пепел %d", [bname, int((KudelRules.state(meta).ash_body as Dictionary).get(body, 0))])
	return line

func _ash_rows(at: Dictionary, vids: Array[String]) -> Array:
	var v: Dictionary = meta.story.get("vows", {})
	var out: Array = [{ "text": "Боги забега", "sub": "призвать или отпустить богов", "enabled": true }]
	for id in vids:
		var row: Dictionary = (at.vows as Dictionary)[id]
		var r := int(v.get(id, 0))
		var mx := int(row.get("max", 1))
		var nxt := Ash.next_rank(v, id, meta.wins, at, meta.bosses_beaten())
		var marks := "●".repeat(r) + "○".repeat(mx - r)
		var kind := Loc.t("правило · ") if bool(row.get("rule", false)) else ""
		var hint := Loc.t(" · выбрать — снять") if nxt == 0 and r > 0 else (Loc.f(" · выбрать — ступень %d", [nxt]) if nxt > 0 else "")
		out.append({ "text": "%s  %s" % [Loc.t(String(row.get("name", id))), marks], "sub": "%s%s%s%s" % [kind, Loc.t(String(row.get("desc", ""))), Loc.f(" · вес %d", [int(row.get("weight", 1))]), hint],
			"enabled": nxt > 0 or r > 0, "note": "Пепел исчерпан: победите ещё раз" if meta.wins > 0 or meta.bosses_beaten() > 0 else "Узлы откроются после первого хозяина" })
	return out

## After a tree purchase or toggle: the base effects follow the save (a run
## takes its own snapshot at start), then the usual save.
func _legacy_changed() -> void:
	Legacy.fx = Legacy.effects(meta, Legacy.table())
	_changed()

# ---------------- Витки Нави at the Пророк ----------------

## The Пророк's «Виток Нави» row: the picked виток and the opened count. Pure over meta.
static func navi_row(m: MetaState, t: Dictionary) -> Dictionary:
	return { "text": "Виток Нави", "sub": Loc.f("сейчас: %s · открыто до витка %d", [Navi.title_of(Navi.picked(m), t), Navi.reached(m)]), "enabled": true }

## «следующий: Виток N · Закон …» or the line for the last виток. Pure.
static func navi_next(m: MetaState, t: Dictionary) -> String:
	var nx := Navi.reached(m) + 1
	if nx > Navi.cap(t) or Navi.law_of(nx, t).is_empty():
		return "все витки открыты"
	return Loc.f("следующий: %s", [Navi.title_of(nx, t)])

## Bank line of the виток list. Pure.
static func navi_bank(m: MetaState, t: Dictionary) -> String:
	return Loc.f("Открыто витков: %d · %s", [Navi.reached(m), navi_next(m, t)])

## One row per opened виток 0..max: its law and what it does; the picked one marked. Pure.
static func navi_rows(m: MetaState, t: Dictionary) -> Array:
	var out: Array = []
	var cur := Navi.picked(m)
	for n in range(0, Navi.reached(m) + 1):
		var law := Navi.law_of(n, t)
		var text := Loc.t("Явь — без законов Нави") if n == 0 else Loc.f("Виток %d · %s", [n, String(law.get("name", ""))])
		if n == cur:
			text = "● " + text + Loc.t("   (выбран)")
		var sub := Loc.t("нечисть как прежде") if n == 0 else Loc.t(String(law.get("desc", "")))
		if n > 1:
			sub += Loc.f(" · и законы витков 1–%d", [n - 1])
		out.append({ "text": text, "sub": sub, "enabled": true })
	# the next виток's law, not pickable yet: what the next win brings
	var nx := Navi.reached(m) + 1
	var nl := Navi.law_of(nx, t)
	if nx <= Navi.cap(t) and not nl.is_empty():
		out.append({ "text": Loc.f("Следующий: %s", [Navi.title_of(nx, t)]), "sub": Loc.t(String(nl.get("desc", ""))), "enabled": false,
			"note": Loc.f("откроется победой на витке %d", [Navi.reached(m)]) })
	return out

# ---------------- Родовое древо ----------------

## «Жар-цвет 12 · угли 900 · виток открыт до 3» over the tree menus. Pure over meta.
static func legacy_bank(m: MetaState, t: Dictionary) -> String:
	var cur: Dictionary = t.get("currency", {})
	var line := Loc.f("%s %d · угли %d · витки открыты до %d", [String(cur.get("name", "Жар-цвет")), Legacy.fern(m), m.embers, Navi.reached(m)])
	if Legacy.full(m, t):
		line += Loc.t(" · древо полное: цвет идёт углями")
	return line

## One row per branch: name, desc, ranks bought of all. Pure over meta.
static func legacy_branch_rows(m: MetaState, t: Dictionary) -> Array:
	var out: Array = []
	for b: Dictionary in t.get("branches", []):
		var have := 0
		var all := 0
		var open := 0
		for n: Dictionary in Legacy.branch_nodes(String(b.id), t):
			have += Legacy.rank(m, String(n.id))
			all += Legacy.max_rank(n)
			if Legacy.block(m, String(n.id), t) == "":
				open += 1
		var sub := Loc.f("%s · ступеней %d из %d", [String(b.get("desc", "")), have, all])
		if open > 0:
			sub += Loc.f(" · можно купить: %d", [open])
		out.append({ "text": Loc.t(String(b.get("name", b.id))), "sub": sub, "enabled": true })
	return out

## Why a bought node sleeps this run in `m` ("" = it acts): «Крепче узелок»
## needs the Капище «Крепкий узелок», «Тёплый привал» sleeps under «Холодный привал».
static func legacy_sleep(m: MetaState, n: Dictionary) -> String:
	var fx: Dictionary = n.get("effects", {})
	if fx.has("revive_hp") and int(m.up.get("second", 0)) <= 0:
		return "нужен Крепкий узелок (Капище)"
	if fx.has("haven_heal") and Ash.mult_of("haven_heal", m.story.get("vows", {}), Ash.table()) <= 0.0:
		return "спит под обетом"
	return ""

## Node rows of one branch: name with ranks ●○, desc, the next rank's price or
## «откроется на витке N», off / sleeping marks. Pure over meta.
static func legacy_node_rows(m: MetaState, t: Dictionary, ns: Array) -> Array:
	var out: Array = []
	for n: Dictionary in ns:
		var id := String(n.id)
		var r := Legacy.rank(m, id)
		var mx := Legacy.max_rank(n)
		var blk := Legacy.block(m, id, t)
		var text := "%s  %s" % [Loc.t(String(n.get("name", id))), "●".repeat(r) + "○".repeat(mx - r)]
		if Legacy.is_off(m, id):
			text += Loc.t("   (погашен)")
		var sub := Loc.t(String(n.get("desc", "")))
		var price: Array = []
		var note := ""
		match blk:
			"max":
				sub += Loc.t(" · все ступени")
			"locked":
				# the disabled row shows the note after the sub; an enabled (bought) one in the sub
				note = Loc.f("откроется на витке %d", [Legacy.rank_level(n, r + 1)])
				if r > 0:
					sub += Loc.f(" · ступень %d %s", [r + 1, note])
			"excl":
				note = Loc.f("нельзя вместе с «%s»", [String(Legacy.node(String(n.excl), t).get("name", n.excl))])
			_:
				var c := Legacy.cost(n, r + 1, t)
				sub += Loc.f(" · ступень %d", [r + 1])
				var fern := Legacy.fern(m)
				price = [{ "text": Loc.f("угли %d", [int(c.embers)]) if m.embers >= int(c.embers) else Loc.f("угли %d/%d", [m.embers, int(c.embers)]), "ok": m.embers >= int(c.embers) },
					{ "text": Loc.f("цвет %d", [int(c.fern)]) if fern >= int(c.fern) else Loc.f("цвет %d/%d", [fern, int(c.fern)]), "ok": fern >= int(c.fern) }]
				if blk == "fern":
					note = "Не хватает Жар-цвета"
				elif blk == "embers":
					note = "Не хватает углей"
		var sl := legacy_sleep(m, n) if r > 0 else ""
		if sl != "":
			sub += " · " + Loc.t(sl)
		if r > 0 and blk != "":
			sub += Loc.f(" · выбрать — %s", ["зажечь" if Legacy.is_off(m, id) else "погасить"])
		out.append({ "text": text, "sub": sub, "enabled": blk == "" or r > 0, "note": note, "price": price })
	return out

func _changed() -> void:
	if meta.embers < _embers:
		StoryRules.note_embers_spent(meta, _embers - meta.embers)
	_embers = meta.embers
	if on_change.is_valid():
		on_change.call()

func _draw() -> void:
	var g := Tune.f("ground_y")
	var w := float(Tune.table("base").get("width", 2700))
	# The rendered Застава backdrop (visuals.json "base" layers, Room's Backdrop)
	# replaces the sky, palisade and houses below; they stay as the fallback.
	if not has_backdrop_art():
		_draw_yard(g, w)
	else:
		# Review r2 D21: the painted near layer's cobbles and grass are the
		# floor the hero walks on (visuals.json "base", near layer tex_y), so no
		# flat board strip over them: only dark earth below the painted strip,
		# feathered so the art's edge never shows as a line.
		var lip := float(Tune.table("base").get("floor_art_lip", 34))
		for k in 6:
			draw_rect(Rect2(-400, g + lip + k * 4.0, w + 800, 4.0), Color("#120c0a", 0.25 + 0.12 * k))
		draw_rect(Rect2(-400, g + lip + 24.0, w + 800, 400), Color("#120c0a"))
		return
	# boards
	draw_rect(Rect2(-400, g, w + 800, 400), Color("#2A1A12"))
	var bx := -400.0
	while bx < w + 400:
		draw_rect(Rect2(bx, g, 118, 22), Color("#7A5232"))
		bx += 122.0
	draw_line(Vector2(-400, g), Vector2(w + 400, g), Color("#C8902E"), 3.0)

## True when every image layer of visuals.json "base" exists (the backdrop shows them).
static func has_backdrop_art() -> bool:
	var layers: Array = (Tune.table("visuals").get("base", {}) as Dictionary).get("layers", [])
	var n := 0
	for spec: Dictionary in layers:
		var paths: Array = spec.get("tex_list", [])
		if paths.is_empty() and String(spec.get("tex", "")) != "":
			paths = [String(spec.tex)]
		for t: Variant in paths:
			if not ResourceLoader.exists(String(t)):
				return false
			n += 1
	return n > 0

## The old procedural yard: night sky, palisade, log houses (fallback).
func _draw_yard(g: float, w: float) -> void:
	draw_rect(Rect2(-400, g - 1100, w + 800, 1100), Color("#1D2433"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 70:
		draw_circle(Vector2(rng.randf_range(-300, w + 300), g - rng.randf_range(420, 1080)), rng.randf_range(1.0, 2.4), Color("#EDE6F2", 0.5))
	# palisade
	var x := -300.0
	while x < w + 300:
		var ph := 300.0 + rng.randf_range(-20, 20)
		draw_colored_polygon(PackedVector2Array([Vector2(x, g), Vector2(x, g - ph), Vector2(x + 20, g - ph - 34), Vector2(x + 40, g - ph), Vector2(x + 40, g)]), Color("#2A1A12"))
		x += 44.0
	# log houses with lit windows
	for hx: float in [250.0, 1150.0, 2050.0]:
		var hw := 380.0
		draw_rect(Rect2(hx, g - 250, hw, 250), Color("#5B3A24"))
		for k in 8:
			draw_line(Vector2(hx, g - 250 + k * 31), Vector2(hx + hw, g - 250 + k * 31), Color("#2A1A12"), 3.0)
		draw_colored_polygon(PackedVector2Array([Vector2(hx - 30, g - 250), Vector2(hx + hw * 0.5, g - 400), Vector2(hx + hw + 30, g - 250)]), Color("#7A5232"))
		draw_polyline(PackedVector2Array([Vector2(hx - 30, g - 250), Vector2(hx + hw * 0.5, g - 400), Vector2(hx + hw + 30, g - 250)]), Color("#C8902E"), 4.0)
		for wx: float in [hx + 70, hx + hw - 130]:
			draw_circle(Vector2(wx + 30, g - 150), 90, Color("#FF9A3C", 0.06))
			draw_rect(Rect2(wx, g - 180, 60, 56), Color("#FF9A3C", 0.85))
			draw_rect(Rect2(wx, g - 180, 60, 56), Color("#2A1A12"), false, 5.0)
		# chimney smoke
		for k in 4:
			draw_circle(Vector2(hx + hw * 0.7 + k * 14, g - 430 - k * 40), 16 + k * 6, Color("#A99C86", 0.08))
