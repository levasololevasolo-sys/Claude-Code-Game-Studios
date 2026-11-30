## Run summary (GDD economy-and-meta §3.8; redesign И-7 «Рушник забега»: the
## embroidered towel on the left, RunTowel, with its key on the right; the killer's
## advice and the Узел гибели lines, Н-8): outcome, where and by
## whom the hero fell, rooms cleared, the build, the run's loot and the bank
## «было → стало». Enter / E / pad A / a click on the button starts a new run
## (emits `closed`) after the ChoiceInput lockout; J / Space never close it (BUG-0003). The
## «На что хватает»: the nearest armor goal (ShopRules.next_goal); R / pad Y
## leaves with `quick` set (the next run starts without the base). 1920x1080 layout.
class_name RunSummaryScreen
extends Control

## Emitted when the player leaves the screen.
signal closed

## The «новый забег» button, local px (mouse hit test and hover highlight).
## Wide enough for the whole hint line at size 28 (review r2 D8: it clipped).
const BUTTON: Rect2 = Rect2(Vector2(500, 960), Vector2(920, 60))
const OUTCOME: Dictionary = { "dead": "Пал", "home": "Вернулся с добычей", "win": "Победа", "quit": "Ушёл" }

## Game.end_run() result.
var summary: Dictionary = {}
## Build of the finished run (for rune names).
var build: RunBuild
## Keyboard / gamepad / mouse reader with the confirm lockout (BUG-0002, BUG-0003).
var input: ChoiceInput
## Mouse is over the button.
var hover: bool = false
## Left with «сразу в бой» (R / pad Y): the next run starts without the base.
var quick: bool = false

func _ready() -> void:
	UiArt.warm()  # the painted skin, loaded before the first _draw
	process_mode = Node.PROCESS_MODE_ALWAYS
	size = Vector2(1920, 1080)
	input = ChoiceInput.make(Tune.f("screen_input_lock"))
	BuildInfo.add_label(self, true)  # DO-02: the build stamp, bottom-centre, so a bug shot carries the commit
	get_tree().paused = true

func _process(dt: float) -> void:
	input.tick(dt)

func _unhandled_input(ev: InputEvent) -> void:
	var q := (ev is InputEventKey and (ev as InputEventKey).pressed and not (ev as InputEventKey).echo
		and (ev as InputEventKey).physical_keycode == KEY_R) \
		or (ev is InputEventJoypadButton and (ev as InputEventJoypadButton).pressed and (ev as InputEventJoypadButton).button_index == JOY_BUTTON_Y)
	if q and not input.locked():
		get_viewport().set_input_as_handled()
		quick = true
		close()
		return
	if input.read(ev, 1).act == ChoiceInput.Act.CONFIRM:
		get_viewport().set_input_as_handled()
		close()

func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion:
		var h := BUTTON.has_point((ev as InputEventMouseMotion).position)
		if h != hover:
			hover = h
			queue_redraw()
	if input.read(ev, 1, [BUTTON]).act == ChoiceInput.Act.PICK:
		accept_event()
		close()

## Closes the screen and unpauses.
func close() -> void:
	get_tree().paused = false
	closed.emit()
	queue_free()

## Text lines of the summary (also logged by the run check).
## «Трофеи хозяев: …» for the run's trophies ([{id, zavet}], БС-1), "" when none.
static func trophy_line(trophies: Array) -> String:
	var names: PackedStringArray = []
	for t: Variant in trophies:
		if not t is Dictionary:
			continue
		var r := MiniBossRules.row(Tune.table(MiniBossRules.TABLE), String(t.get("id", "")))
		names.append("«%s»%s" % [(r.get("trophy", {}) as Dictionary).get("name", t.id), " (заветный)" if bool(t.get("zavet", false)) else ""])
	return "" if names.is_empty() else "Трофеи хозяев: " + ", ".join(names)

func lines() -> PackedStringArray:
	var run: Dictionary = summary.get("run", {})
	var out: PackedStringArray = []
	var loc: Dictionary = Tune.table("locations").get(RunRoute.key_in(run.get("route", []) if run.get("route") is Array else [], int(run.get("tier", 1))), {})
	# Pieces are translated before they are joined (honest-review r3 BUG-a):
	# a joined line has no row of its own in assets/l10n/strings.csv.
	var where := "%s, %s" % [Loc.t(String(loc.get("name", "?"))), Loc.t("логово") if run.get("stage") == "lair" else (Loc.t("привал") if run.get("stage") == "haven" else Loc.t("комната %d") % int(run.get("room_k", 1)))]
	out.append(Loc.t("Где: ") + where)
	var navi := navi_line()
	if navi != "":
		out.append(navi)
	out.append("Сложность: " + Difficulty.name_of(String(summary.get("difficulty", Difficulty.DEFAULT)), Difficulty.table())
		+ ("   Пепел %d" % int(summary.ash) if int(summary.get("ash", 0)) > 0 else ""))
	if String(run.get("killed_by", "")) != "":
		var how := String(run.get("killed_how", ""))
		out.append("Кто убил: " + String(run.killed_by) + (" (%s)" % how if how != "" else ""))
		var krow: Variant = Tune.table("enemies").get(String(run.get("killer_id", "")), null)
		if krow is Dictionary:  # И-7: the killer card's advice (grudge.json rules)
			var gcfg := Tune.table("grudge")
			out.append(Loc.t(String((gcfg.get("summary", {}) as Dictionary).get("advice", "%s"))) % Loc.t(GrudgeRules.rule(String((krow as Dictionary).get("role", "")), gcfg)))
	out.append("Комнат зачищено: %d   Убито врагов: %d   Хозяев логова повержено: %d" % [int(run.get("rooms_cleared", 0)), int(run.get("kills", 0)), int(run.get("bosses", 0))])
	var tro := trophy_line(run.get("trophies", []))
	if tro != "":
		out.append(tro)
	if build and not build.held().is_empty():
		out.append("Дары богов в этом забеге:")  # review r2 D24: the rows had no heading
		for id in build.held():
			var lvl := build.level(id)
			out.append("  %s — %s%s" % [RunBuild.SLOT_LABEL.get(build.slot_of(id), ""), build.row(id).get("name", id), " (ур. %d)" % lvl if lvl > 0 else ""])
	var res: Dictionary = run.get("res", {})
	var res_txt: PackedStringArray = []
	for k: String in res:
		res_txt.append("%s %d" % [Loc.t(RunDirector.res_name(k)), int(res[k])])
	out.append(Loc.t("Добыча забега: угли %d   %s") % [int(run.get("embers", 0)), ", ".join(res_txt)])
	if int(summary.get("embers_lost", 0)) > 0:
		out.append("Угли забега: %d потеряно в Нави, %d донесено в банк" % [int(summary.embers_lost), int(summary.get("embers_banked", 0))])
	var b0: Dictionary = summary.get("bank_before", {})
	var b1: Dictionary = summary.get("bank_after", {})
	out.append("Банк углей: %d → %d   (забегов всего: %d)" % [int(b0.get("embers", 0)), int(b1.get("embers", 0)), int(b1.get("runs", 0))])
	out.append_array(legacy_lines(summary, Navi.table(), Legacy.table()))
	var bank: Variant = summary.get("bank_after", null)
	if bank is Dictionary and not (bank as Dictionary).is_empty():
		var bm := MetaState.from_dict(bank)
		var goal := ShopRules.next_goal(bm, Tune.table("armor"))
		if goal != "":
			out.append(goal)
		# Кудель Пряхи (ТЗ-LO-01 rule 8): the nearest task, the run's weapon first.
		var run_arm: Dictionary = (summary.get("run", {}) as Dictionary).get("arm", {})
		var kl := KudelRules.summary_line(bm, KudelRules.table(), KudelRules.body_of(String(run_arm.get("id", bm.weapon))))
		if kl != "":
			out.append(kl)
		var nk: Array = summary.get("kudel_new", [])
		if not nk.is_empty():
			out.append(Loc.f("Кудель: выполнено %d — награда ждёт у Пряхи", [nk.size()]))
	out.append_array(GrudgeRules.summary_lines(summary.get("grudge", {}), Tune.table("grudge")))
	if not bool(summary.get("saved", false)):
		out.append("Сохранение НЕ записано — см. журнал")
	return out

## Витки Нави and Родовое древо lines of a summary (navi-legacy §3.3-3.4): on a
## win that opened a new виток «Открыт виток N: закон — что делает», the
## Жар-цвет earned (or its embers once the tree is full) and the first-clear
## embers. `nt` = navi.json, `lt` = navi_legacy.json. Pure.
static func legacy_lines(s: Dictionary, nt: Dictionary, lt: Dictionary) -> PackedStringArray:
	var out: PackedStringArray = []
	var won := String(s.get("outcome", "")) == "win"
	var mx := int(s.get("navi_max_after", 0))
	if won and mx > int(s.get("navi_max_before", mx)):
		var law := Navi.law_of(mx, nt)
		# two lines: the long law text would shrink the whole line (review of legacy-summary-win.png)
		out.append("Открыт виток %d: %s —" % [mx, String(law.get("name", ""))])
		out.append("   " + String(law.get("desc", "")))
	var f: Dictionary = s.get("fern", {}) if s.get("fern") is Dictionary else {}
	var nm := String((lt.get("currency", {}) as Dictionary).get("name", "Жар-цвет"))
	if int(f.get("overflow", 0)) > 0:
		out.append("%s → угли: +%d (древо полное)" % [nm, int(f.overflow)])
	elif int(f.get("fern", 0)) > 0:
		var parts: PackedStringArray = []
		if int(f.get("boss", 0)) > 0:
			parts.append("хозяева %d" % int(f.boss))
		if int(f.get("win", 0)) > 0:
			parts.append("победа %d" % int(f.win))
		if int(f.get("first", 0)) > 0:
			var n0 := int(s.get("navi_before", 0))
			parts.append("Дар Пряхи %d" % int(f.first) if n0 == 0 else "первая победа на витке %d: %d" % [n0, int(f.first)])
		out.append("%s: +%d   (%s)" % [nm, int(f.fern), ", ".join(parts)])
	if int(f.get("embers", 0)) > 0:
		out.append("Виток %d покорён: +%d углей" % [int(s.get("navi_before", 0)), int(f.embers)])
	return out
## Сюжет слоями (story-layers §8, navi_lines.json summary_lines): after a win
## that opened a new виток, the one-liner of the виток just conquered, once its
## scene has played («Виток 6. …» recaps «Не сейчас», never spoils it); on the
## «Деды» clear the closing line; after it the epilogue rotation
## (NaviStory.summary_for). "" otherwise or on виток 0.
func navi_line() -> String:
	if summary.has("navi_line"):  # Game.end_run settled it (NaviStory.summary_settle)
		return String(summary.navi_line)
	return NaviStory.summary_for(summary)

func _draw() -> void:
	var font: Font = UiFont.get_font()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.02, 0.03, 0.92))
	var outcome := String(OUTCOME.get(summary.get("outcome", "dead"), "Конец забега"))
	draw_string(UiFont.title(), Vector2(0, 170), Loc.t(outcome), HORIZONTAL_ALIGNMENT_CENTER, size.x, UiFont.px(72), Color("#e8c48a"))
	draw_string(font, Vector2(0, 225), Loc.t("Итоги забега"), HORIZONTAL_ALIGNMENT_CENTER, size.x, UiFont.px(28), Color(0.7, 0.7, 0.65))
	# Рушник забега (redesign И-7): the towel on the left, its key on the right.
	var tcfg := Tune.table("run_towel")
	var tr: Array = tcfg.get("rect", [150, 96, 300, 900])
	var ms := towel()
	RunTowel.draw(self, Rect2(float(tr[0]), float(tr[1]), float(tr[2]), float(tr[3])), ms, tcfg, towel_pattern())
	_draw_legend(font, ms, tcfg)
	# Lines shrink a little when there are many, so the button stays clear.
	var ls := PackedStringArray()
	for l0 in lines():
		ls.append_array(split_long(l0, font, 30, 920.0))
	var tale := bylina()  # redesign Н-3 / И-7: Баюн's былина under the lines
	var step := minf(46.0, (610.0 - (40.0 + 36.0 * tale.size() if not tale.is_empty() else 0.0)) / maxf(1.0, ls.size()))
	var fs := clampi(int(step * 0.66), 22, 30)
	var y := 320.0
	for l in ls:
		# a long line breaks after a sentence and then shrinks a little to fit
		# before the towel key (it was cut off)
		for part in split_long(l, font, fs, 920.0):
			var lfs := fs
			while lfs > 18 and font.get_string_size(Loc.t(part), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(lfs)).x > 920.0:
				lfs -= 1
			draw_string(font, Vector2(560, y), Loc.t(part), HORIZONTAL_ALIGNMENT_LEFT, 920, UiFont.px(lfs), Color("#f0ead8"))
			y += step
	if not tale.is_empty():
		var bcfg := Tune.table("bayun")
		var bcol := Color(String(bcfg.get("colour", "#C8B0E8")))
		y += 6.0
		draw_string(font, Vector2(560, y), Loc.t(String(bcfg.get("heading", "Баюн сказывает:"))), HORIZONTAL_ALIGNMENT_LEFT, 920, UiFont.px(24), bcol)
		y += 36.0
		for t in tale:
			var tfs := 24
			while tfs > 16 and font.get_string_size(Loc.t(t), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(tfs)).x > 920.0:
				tfs -= 1
			draw_string(font, Vector2(580, y), Loc.t(t), HORIZONTAL_ALIGNMENT_LEFT, 900, UiFont.px(tfs), Color("#f0ead8").lerp(bcol, 0.35))
			y += 36.0
	if not UiArt.draw_nine(self, BUTTON, "button_hover" if hover else "button_normal"):
		draw_rect(BUTTON, Color(1.0, 0.82, 0.48, 0.22 if hover else 0.08))
		draw_rect(BUTTON, Color("#ffd27a") if hover else Color(1.0, 0.82, 0.48, 0.45), false, 4.0 if hover else 2.0)
	draw_string(font, Vector2(0, 1000), Loc.t("Enter / E / A — на заставу     R / Y — сразу в бой"), HORIZONTAL_ALIGNMENT_CENTER, size.x, UiFont.px(28), Color("#2a1608") if hover and UiArt.texture("button_hover") != null else Color("#ffd27a"))

## Баюн's 3-line былина of this run (Bylina over assets/data/bayun.json).
func bylina() -> PackedStringArray:
	var gods: Array = []
	if build:
		for id in build.held():
			gods.append(build.god_of(id))
	var bank: Dictionary = summary.get("bank_after", {})
	var flags: Dictionary = (bank.get("story", {}) as Dictionary).get("flags", {}) if bank.get("story", {}) is Dictionary else {}
	var f := Bylina.facts(summary, gods, "Ждан" if flags.has("hero_named") else "Нитка")
	return Bylina.compose(Tune.table("bayun"), f, int(f.get("runs", 0)))

## Colours of the Кудель rushnik pattern this towel wears (the last taken, from
## the bank after the run); [] for none.
func towel_pattern() -> Array[Color]:
	var bank: Variant = summary.get("bank_after", null)
	if not bank is Dictionary or (bank as Dictionary).is_empty():
		return []
	var kt := KudelRules.table()
	return KudelRules.rushnik_colors(KudelRules.towel_pattern(MetaState.from_dict(bank)), kt)

## Motifs of the towel for this summary (RunTowel.motifs).
func towel() -> Array[Dictionary]:
	var gods: Array = []
	if build:
		for id in build.held():
			gods.append(build.god_of(id))
	return RunTowel.motifs(summary.get("run", {}), gods, String(summary.get("outcome", "dead")), summary.get("grudge", {}))

## The towel's key: each kind of motif sewn this run with its count.
func _draw_legend(font: Font, ms: Array[Dictionary], cfg: Dictionary) -> void:
	var count := {}
	var order: Array[String] = []
	for m in ms:
		var id := String(m.m)
		if not count.has(id):
			order.append(id)
		count[id] = int(count.get(id, 0)) + 1
	var x := float(cfg.get("legend_x", 1500))
	var y := 330.0
	var names: Dictionary = cfg.get("names", {})
	draw_string(font, Vector2(x, y - 40), Loc.t("Рушник забега"), HORIZONTAL_ALIGNMENT_LEFT, 380, UiFont.px(26), Color("#e8c48a"))
	var red := Color(String(cfg.get("red", "#b8231c")))
	for id in order:
		draw_rect(Rect2(x - 4, y - 22, 48, 44), Color(String(cfg.get("linen", "#e6d8ba"))))
		draw_rect(Rect2(x - 4, y - 22, 48, 44), Color(String(cfg.get("ink", "#0e0a08"))), false, 3.0)
		RunTowel.motif(self, id, Vector2(x + 20, y), 15.0, red, Color(String(cfg.get("dark", "#3a1410"))))
		draw_string(font, Vector2(x + 58, y + 9), Loc.t(String(names.get(id, id))) + " ×%d" % int(count[id]), HORIZONTAL_ALIGNMENT_LEFT, 340, UiFont.px(22), Color("#f0ead8"))
		y += 54.0


## `l` as one line, or two (broken after its last ". " that keeps the first
## part within `w` px) when it is wider than `w` at size `fs`.
static func split_long(l: String, font: Font, fs: int, w: float) -> PackedStringArray:
	if font.get_string_size(Loc.t(l), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(fs)).x <= w:
		return PackedStringArray([l])
	var cut := -1
	var i := l.find(". ")
	while i >= 0:
		if font.get_string_size(Loc.t(l.substr(0, i + 1)), HORIZONTAL_ALIGNMENT_LEFT, -1, UiFont.px(fs)).x <= w:
			cut = i
		i = l.find(". ", i + 2)
	if cut < 0:
		return PackedStringArray([l])
	return PackedStringArray([l.substr(0, cut + 1), "   " + l.substr(cut + 2)])
