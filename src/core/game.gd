## Game autoload (ADR-0003 § Owner): holds MetaState, the current RunState (or
## null) and its RunRng; loads and writes the current slot file (user://slot_N.json). Systems do not read
## this autoload: the run scene (World + RunDirector) passes state and streams
## to its children. `--fresh` skips reading the save; `--save=<path>` points the
## file elsewhere (checks use it so they never touch the player's save).
extends Node

## Emitted after a save was written (path, ok).
signal saved(path: String, ok: bool)

var save_path: String = "user://save.json"
## The slot holds a save of a newer game version: never written (review P1-5).
var save_locked: bool = false
## True when --save= named the file (checks): no slots, no main menu.
var save_from_args: bool = false
var meta: MetaState = MetaState.new()
var run: RunState = null
var rng: RunRng = null
## Meta as it was when the run started (summary «было → стало»).
var meta_before: Dictionary = {}
## `--navi=N` (debug and checks): the виток of this session, -1 = the save's
## pick. Never written to the save (navi-turns.md; NaviRunLaws).
var navi_override: int = -1

## The виток named by `--navi=N` in `args` (clamped to 0..`cap`), -1 when absent. Pure.
static func navi_from_args(args: PackedStringArray, cap: int) -> int:
	for a in args:
		if a.begins_with("--navi="):
			return clampi(int(a.trim_prefix("--navi=")), 0, cap)
	return -1

func _ready() -> void:
	print(BuildInfo.log_line())  # DO-02: the first line of the log names the build
	UiFont.apply()
	var fresh := false
	navi_override = navi_from_args(OS.get_cmdline_user_args(), Navi.cap(Navi.table()))
	for a in OS.get_cmdline_user_args():
		if a == "--fresh":
			fresh = true
		elif a.begins_with("--save="):
			save_path = a.trim_prefix("--save=")
			save_from_args = true
	if not save_from_args:
		SaveSlots.migrate_old_save()
		save_path = SaveSlots.slot_path(maxi(1, SaveSlots.last_slot()))
	if not fresh:
		load_save()
	_sync_difficulty()

## Plays slot `i`: a new game wipes it (fresh meta, no run), otherwise its save
## is read. Remembers it as the last slot.
func use_slot(i: int, new_game: bool) -> void:
	save_path = SaveSlots.slot_path(i)
	SaveSlots.remember(i)
	if new_game:
		meta = MetaState.new()
		run = null
		rng = null
		meta_before = {}
		_sync_difficulty()
	else:
		load_save()

## Reads the save file into meta and run (missing/broken -> defaults).
func load_save() -> void:
	var d := SaveFile.read(save_path)
	save_locked = bool(d.get("_foreign", false))
	meta = MetaState.from_dict(d.get("meta", {}) if d.get("meta") is Dictionary else {})
	# A save that won before artifacts existed gets them now (artifacts-and-secrets).
	Artifacts.grant_if_cleared(meta, Tune.table("artifacts"))
	run = null
	rng = null
	if d.get("run") is Dictionary:
		run = RunState.from_dict(d.run)
		rng = RunRng.new(run.run_seed)
		rng.load_states(run.rng_states)
	_sync_difficulty()

## Sets the difficulty (GDD difficulty §3.3): meta, the Difficulty helper and the
## save. Takes effect at once; enemies already spawned keep their hp.
func set_difficulty(id: String) -> void:
	meta.difficulty = Difficulty.normalize(id, Difficulty.table())
	_sync_difficulty()
	write_save()

func _sync_difficulty() -> void:
	Difficulty.current = Difficulty.normalize(meta.difficulty, Difficulty.table())
	Ash.vows = (meta.story.get("vows", {}) as Dictionary).duplicate()
	Navi.level = Navi.picked(meta)  # Витки Нави (design/gdd/navi-turns.md)
	if navi_override >= 0:
		Navi.level = navi_override  # --navi=N: this session only, the save keeps its pick
	# Родовое древо (navi-legacy.md): a run acts with its start snapshot, the base with the save.
	Legacy.fx = run.legacy.duplicate() if run != null else Legacy.effects(meta, Legacy.table())

## Picks виток `n` at the Пророк (clamped to the opened ones), resyncs Navi.level
## and writes the save. Returns the picked виток.
func pick_navi(n: int) -> int:
	var v := Navi.pick(meta, n)
	_sync_difficulty()
	write_save()
	return v

## Writes meta and the run snapshot (with stream states). Points of writing:
## haven entry, end of run (ADR-0003); never mid-room.
func write_save() -> bool:
	if save_locked:
		push_warning("Game: the save is from a newer version of the game; not writing over it")
		saved.emit(save_path, false)
		return false
	if run and rng:
		run.rng_states = rng.save_states()
	var ok := SaveFile.write(save_path, { "meta": meta.to_dict(), "run": run.to_dict() if run else null })
	saved.emit(save_path, ok)
	return ok

## Starts a new run on `run_seed` (does not save: the first save is the haven).
func start_run(run_seed: int) -> RunState:
	run = RunState.new()
	run.run_seed = run_seed
	# Родовое древо: the run's snapshot of the tree (navi-legacy §3.5), then the hp it gives.
	run.legacy = Legacy.effects(meta, Legacy.table())
	Legacy.fx = run.legacy.duplicate()
	run.hp = Legacy.max_hp()
	run.max_hp = Legacy.max_hp()
	rng = RunRng.new(run_seed)
	run.gap_need = DoorRules.roll_gap(rng.stream("doors"), Tune.data)
	meta_before = meta.to_dict()
	return run

## economy-and-meta §3.7 endRun: banks the run's loot, counts the run, clears
## the run snapshot, writes the save. Returns the summary data.
func end_run(outcome: String) -> Dictionary:
	var before := meta_before if not meta_before.is_empty() else meta.to_dict()
	var summary := { "outcome": outcome, "run": run.to_dict() if run else {}, "bank_before": before,
		"difficulty": Difficulty.current, "ash": Ash.points() }
	# Родовое древо: the tree exists before this run's win is counted (an old save's gift is not paid twice).
	Legacy.state(meta)
	if run:
		# fix-plan P1-6: death and quit cost a share of the embers; Род's offerings add.
		var base := Tune.table("base")
		var keep := ShopRules.death_keep(meta, base, Tune.f("death_keep"))
		var bonus := ShopRules.offering_bonus(int(meta.up.get("offer", 0)), base.get("offering", {}))
		# «Запасливый род» adds into the Подношение bracket (navi-legacy _effects.embers).
		var got := ShopRules.banked_embers(run.embers, outcome, keep, bonus + Legacy.add("embers"))
		summary["embers_banked"] = got
		if run.daily <= 0:
			RoadPack.note_banked(meta, got, RoadPack.table())  # ТЗ-ED-01: E5 of the bundle price
		summary["embers_lost"] = run.embers - ShopRules.banked_embers(run.embers, outcome, keep, 0.0)
		meta.embers += got
		for k: String in run.res:
			meta.res[k] = int(meta.res.get(k, 0)) + int(run.res[k])
		meta.best_rooms = maxi(meta.best_rooms, run.rooms_cleared)
		# Горн Сварога pity (gods-expansion §3.12): runs in a row without a forge door.
		meta.svarog_dry = 0 if not run.forge_tiers.is_empty() else meta.svarog_dry + 1
		# Узел гибели (redesign Н-8 / СВ-5): settle the old grudge, tie a new one on death.
		var gcfg := Tune.table("grudge")
		summary["grudge_before"] = meta.grudge.duplicate()
		var gs := GrudgeRules.settle(meta.grudge, run.grudge_ev,
			GrudgeRules.make(outcome, summary.run, int(summary.embers_lost), Tune.table("enemies"), gcfg))
		meta.grudge = gs.grudge
		summary["grudge"] = gs
	meta.runs += 1
	# living-world §1.2: the run's fresh events wait for the next base visit.
	var before_bosses: Dictionary = before.get("bosses", {}) if before.get("bosses") is Dictionary else {}
	DialogueRules.record_run(meta, outcome, summary.run, before_bosses, Tune.table("dialogue"))
	StoryRules.record_run(meta, outcome, summary.run, int(Tune.f("story_history_max")))
	# Витки Нави: a win opens the next виток and picks it (the snowball).
	summary["navi_before"] = Navi.picked(meta)
	summary["navi_max_before"] = Navi.reached(meta)
	# Родовое древо: Жар-цвет of the run, on the виток it was played (navi-legacy §3.3).
	var passives: Array = []
	if run:
		passives = (run.build.get("passives", []) as Array) if run.build.get("passives") is Array else []
	summary["fern"] = Legacy.bank_run(meta, Navi.picked(meta), run.bosses if run else 0, outcome == "win",
		int(summary.ash), passives, Legacy.table())
	if outcome == "win":
		Navi.on_win(meta, Navi.table())
	# Кудель Пряхи (ТЗ-LO-01): the best Пепел per weapon body, then the tasks met.
	var daily_run := run != null and run.daily > 0
	if outcome == "win" and run and not daily_run:
		KudelRules.note_win(meta, KudelRules.body_of(String(run.arm.get("id", meta.weapon))), int(summary.ash))
	summary["kudel_new"] = KudelRules.evaluate(meta, KudelRules.table(), daily_run)
	summary["navi_after"] = Navi.picked(meta)
	summary["navi_max_after"] = Navi.reached(meta)
	# Сюжет слоями: the Пророк's виток lines answer the виток just opened (event navi_new).
	NaviStory.note_new(meta, int(summary.navi_max_before), int(summary.navi_max_after))
	summary["navi_line"] = NaviStory.summary_settle(meta, summary)
	_sync_difficulty()
	# The first full clear grants every artifact (artifacts-and-secrets).
	summary["artifacts_new"] = Artifacts.grant_if_cleared(meta, Tune.table("artifacts"))
	run = null
	rng = null
	summary["bank_after"] = meta.to_dict()
	summary["saved"] = write_save()
	return summary
