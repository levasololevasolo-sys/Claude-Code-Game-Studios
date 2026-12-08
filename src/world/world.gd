## Root of the combat scene (formerly Main, ADR-0002): generates one combat room,
## places the hero and sleeping enemy packs (EnemyRoster), wakes packs, runs the camera and is the only owner of
## hit feel: hitstop, screen shake and slam rings. Actors read `hitstop` but
## change these only through request_hitstop(), add_shake() and add_ring().
## Run with `-- --demo=<dir>` to play a scripted check that saves screenshots,
## `-- --enemy-check=<dir>` for the enemy check, `--room=<k>` / `--seed=<n>` to
## pick the room, `--ai-debug` to draw enemy state names, `--amulet=<id>` to pick
## the hero's amulet (ring, beam, wave, knot; amulets.json), `--flare-check=<dir>`
## for the scripted Flare check (GDD amulet-and-flare). Also owns the world slow
## of the Flare "breath" (request_slow, time_mult) and the screen flash.
## Runes (gods-and-runes): `--runes=kupala_s:2,perun_d,duo_storm` starts with
## those runes (id[:level]), `--rune-offer=<god>[:wide]` opens the rune offer
## screen at start, `--god-check=<dir>` runs the scripted per-god check.
## Weapons (weapons-and-loot): `--weapon=<id>` / `--sub=<id>` pick the hero's
## weapons in the legacy modes, `--weapon-check=<dir>` runs the weapon check,
## `--aim-check=<dir>` the secondary-weapon aim check,
## `--boss-check=<dir>` the scripted lair boss fight (Кикимора, enemies-and-elites §3.9),
## `--knight-check=<dir>` the Навий витязь's painted animations check.
## `--limb-check=<dir>` the limb zones check (arm cut, head pop; GDD limb-zones).
## `--parry-check=<dir>` the parry reflect / shield-bearer / thrower check (GDD parry §3.5).
## `--bestiary-check=<dir>` the Топь roster check, each kind vs the hero (GDD bestiary §3.2).
## `--vfx-check=<dir>` the game-feel VFX check (design/art/vfx-spec.md).
## `--story-check=<dir>` plays the prologue with scripted input and a god line
## (tests/integration/story); a new save starts with the Prologue otherwise.
## `--navi-story-check=<dir>` plays the story-layer scenes «Не сейчас» and «Деды».
## `--needle-check=<dir>` wins a tier-5 run on the real Кощей chain (needle, N-4).
## `--hero-shots=<dir>` saves hero rig poses (with `--hero-tier=1..5`, HeroVisual).
## Run mode (default when none of the legacy check flags above is given): a
## RunDirector child plays the run of GDD room-generation-and-doors (rooms, doors,
## lair, haven, summary) on the Game autoload's RunState. `--run-check=<dir>`
## plays it scripted and saves screenshots. The Swamp is one graph level
## (GDD level-structure, LevelMode, `--levels=rooms` for the old chain);
## `--level2-check=<dir>` walks it scripted. `--navi-check=<dir>` with `--navi=N`
## (Game: the виток of the session, the save untouched) checks the витки run laws.
## Esc / pad Start opens the pause menu (PauseMenu: Продолжить, Настройки, На
## заставу). A new save starts on «Былина» with no difficulty
## screen (redesign И-3; difficulty.json ask_on_new_save brings the
## DifficultyChoiceScreen of GDD difficulty §3.2 back), never under a check flag. `--settings-check=<dir>` runs
## the scripted settings check (tests/integration/core).
class_name World
extends Node2D

## Seconds of freeze left after a hit; actors skip their update while above 0.
## Read-only for actors: use request_hitstop().
var hitstop: float = 0.0
## Current screen shake strength in px. Read-only for actors: use add_shake().
var shake: float = 0.0
## Active slam shock rings: {p: Vector2, r: float, t: float}.
var rings: Array[Dictionary] = []
var room: Room
var player: Player
var cam: Camera2D
var hud: Label
var room_k: int = 2
var tier: int = 1
var seed_value: int = 1
## Draw each enemy's state name (AI debugging).
var ai_debug: bool = false
## Amulet id the hero wears (--amulet=, default from tuning "amulet_default").
var amulet_id: String = "ring"
## Screen flash 0..1 (Flare), decays by flash_decay per s (the white flash of PostFx).
var flash: float = 0.0
## World time multiplier while slow_t > 0 (Flare breath, ×flare_slow).
var slow: float = 1.0
var slow_t: float = 0.0
var ward: Ward
## Time of day of the room's location ("day", "dusk", "night"; TimeOfDay).
var time_of_day: String = TimeOfDay.DEFAULT
## True while the hero is in an open-sky room (LevelFlow.open_sky): the sun
## shafts show only there (SunRays reads it).
var surface: bool = true
## Extra lights and the Flare reveal of «Явь и Навь» (overhaul plan Б-4).
var nav_light: NavLight
## «Сияние» (redesign С-5): what the hero's light does with the aura rune.
var light_aura: LightAura
## Перекрёсток (С-9 / СВ-6): Навьи spawn nav_mult times over (set by RunDirector).
var nav_mult: float = 1.0
var amulet_hud: AmuletHud
## The hero's runes for this run; kept across rooms (gods-and-runes §3.2).
var build: RunBuild
## Seeded stream of rune offers; in run mode the RunRng "boons" stream (ADR-0003).
var offer_rng: RandomNumberGenerator = RandomNumberGenerator.new()
## The run flow (null in the legacy check modes).
var director: RunDirector
## Weapons in hand, kept across rooms (weapons-and-loot §3.9). arm null = the
## Player default (Меч-кладенец ★, legacy checks); sub_arm null = empty slot.
var arm: Weapon
var sub_arm: Weapon
## The hero's second main weapon (overhaul plan Б-2); null = one hand.
var spare_arm: Weapon
var weapon_hud: WeaponHud
## The comparison card of the weapon the hero stands by (screen-anchored).
var loot_card: LootCard
## The painted health / shield bars (HUD).
var hero_bars: HeroBars
## Embers and resources of the run under the health bar (fix-plan P1-11).
var run_hud: RunHud
## The HUD layer (health, ring, weapons); hidden while a story scene plays (review P0-10).
var hud_layer: CanvasLayer
## The story scene playing now (the prologue), null when none.
var scene_node: Node
## True in the first run of a save (meta.runs == 0): the amulet charge caps at
## c_cap_first_run (amulet-and-flare §3.10, AC 3). Set by RunDirector; false in
## the legacy check modes (BUG-0001).
var first_run: bool = false
## Bought armor (MetaState.armor) the hero wears in every room; empty in the
## legacy check modes (their --hero-tier stays in charge). Set by RunDirector.
var hero_armor: Dictionary = {}

## Flags that start the old single-room checks instead of a run.
const LEGACY_FLAGS: Array[String] = ["--level-check=", "--demo=", "--enemy-check=", "--flare-check=", "--light-check=", "--god-check=", "--rune-offer=", "--room=", "--weapon-check=", "--hero-shots=", "--boss-check=", "--finisher-check=", "--boss-intro-check=", "--finisher-film=", "--limb-check=", "--parry-check=", "--vis-shots=", "--base-view", "--aim-check=", "--sub-fx-check=", "--bestiary-check=", "--frost-check=", "--vfx-check=", "--outfit-check=", "--hero-v2-check=", "--boss-fight=", "--uptime-probe=", "--crossroads-check=", "--wave2-check=", "--lore-check=", "--encounter-check=", "--feel-check=", "--miniboss-check=", "--gods3-check=", "--meet-check=", "--features-check=", "--late-chunks-check=", "--phase-fx-check=", "--boss-fx-check=", "--swap-check=", "--knight-check=", "--hpbar-shots="]

## Base camera offset (shake rides on it). The framing (the hero below centre,
## look-ahead, fall lead) is CameraFollow's, tuned in visuals.json "camera".
const CAM_OFFSET: Vector2 = Vector2.ZERO
## HUD text size in 1080p screen px (ADR-0004: HUD is laid out for 1920x1080, not
## scaled by the camera). Moves to assets/ui/theme.tres when the theme exists.
const HUD_FONT_SIZE: int = 27
## HUD margin from the top-left corner, 1080p screen px.
## The debug text sits under the amulet and weapon panel and shows only after F3
## (visual-upgrade-plan §2.8).
const HUD_MARGIN: Vector2 = Vector2(24, 190)
## Top-left of the amulet charge ring, 1080p screen px (top-left, art-bible §7).
const HUD_RING_POS: Vector2 = Vector2(28, 24)
## Top-left of the weapon panel (weapons-and-loot §6 HUD), next to the amulet, 1080p screen px.
const HUD_WEAPON_POS: Vector2 = Vector2(360, 30)
## Health bar, under the amulet ring and the weapon panel (1080p px).
const HUD_BARS_POS: Vector2 = Vector2(30, 172)
## Run loot line (RunHud) under the health and shield bars.
const HUD_RUN_POS: Vector2 = Vector2(36, 266)
## Build bar (И-4, BuildBar): bottom-left, clear of the bars and the minimap.
const HUD_BUILD_POS: Vector2 = Vector2(36, 948)
## Debug text shown (F3 toggles; kept across rooms). `--debug-hud` starts with it on.
static var debug_hud: bool = false
## Camera follow state (owner 2026-11-30, visual-upgrade-plan §2.7): where the
## view centre goes each frame; LevelFlow sets its room bounds and dead_k.
var cam_follow: CameraFollow
## Air of the room (particles, dust, hero glow).
var atmosphere: Atmosphere
## The whole-location level in graph mode (GDD level-structure), null in a single room.
var level_room: LevelRoom
## Витки run laws of this room (null at виток 0).
var navi_run: NaviRun

func _ready() -> void:
	# Hit-feel clocks tick before the hero and the enemies (Player sets -1).
	process_physics_priority = -2
	InputSetup.register()
	# Developer console (overhaul plan Т-9): debug builds only, ` opens it.
	if OS.is_debug_build():
		var dc := DevConsole.new()
		dc.world = self
		add_child(dc)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			seed_value = int(a.trim_prefix("--seed="))
		elif a.begins_with("--room="):
			room_k = maxi(1, int(a.trim_prefix("--room=")))
		elif a.begins_with("--tier="):
			tier = clampi(int(a.trim_prefix("--tier=")), 1, 5)
		elif a == "--ai-debug":
			ai_debug = true
		elif a == "--debug-hud":
			debug_hud = true
		elif a.begins_with("--amulet="):
			amulet_id = a.trim_prefix("--amulet=")
		elif a.begins_with("--runes="):
			build = RunBuild.from_arg(a.trim_prefix("--runes="))
		elif a.begins_with("--weapon="):
			arm = Weapon.from_dict({ "id": a.trim_prefix("--weapon=") })
		elif a.begins_with("--sub="):
			sub_arm = Weapon.from_dict({ "id": a.trim_prefix("--sub="), "kind": Weapon.SUB })
		elif a.begins_with("--spare="):
			spare_arm = Weapon.from_dict({ "id": a.trim_prefix("--spare=") })
	if build == null:
		build = RunBuild.make()
	offer_rng.seed = seed_value * 7919 + 17
	if not Tune.table("amulets").has(amulet_id) or amulet_id.begins_with("_"):
		push_error("World: unknown amulet '%s', using ring" % amulet_id)
		amulet_id = "ring"
	RenderingServer.set_default_clear_color(Color("#0c1418"))
	var fps_layer := CanvasLayer.new()
	fps_layer.layer = 100
	fps_layer.name = "FpsLayer"
	fps_layer.add_child(FpsLabel.new())
	add_child(fps_layer)
	var legacy := false
	for a in OS.get_cmdline_user_args():
		for f in LEGACY_FLAGS:
			if a.begins_with(f):
				legacy = true
	if legacy and OS.get_cmdline_user_args().has("--base-view"):
		_base_view()
	elif legacy:
		start_room()
	elif wants_main_menu(OS.get_cmdline_user_args(), bool(get_node("/root/Game").get("save_from_args"))):
		var mm := MainMenu.new()
		mm.start.connect(func(slot: int, new_game: bool) -> void:
			get_node("/root/Game").call("use_slot", slot, new_game)
			_launch())
		mm.daily.connect(func(slot: int) -> void:
			get_node("/root/Game").call("use_slot", slot, false)
			_launch(DailyRules.today()))
		show_screen.call_deferred(mm, 40)
	else:
		_launch()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--demo="):
			var d: Node = (load("res://tests/integration/core/demo_driver.gd") as GDScript).new()
			d.set("out_dir", a.trim_prefix("--demo="))
			add_child(d)
		elif a.begins_with("--enemy-check="):
			var c: Node = (load("res://tests/integration/enemies/enemy_check_driver.gd") as GDScript).new()
			c.set("out_dir", a.trim_prefix("--enemy-check="))
			add_child(c)
		elif a.begins_with("--rune-offer="):
			var bits := a.trim_prefix("--rune-offer=").split(":")
			open_rune_offer.call_deferred(bits[0], bits.size() > 1 and bits[1] == "wide")
		elif a.begins_with("--god-check="):
			var gc: Node = (load("res://tests/integration/gods/god_check_driver.gd") as GDScript).new()
			gc.set("out_dir", a.trim_prefix("--god-check="))
			add_child(gc)
		elif a.begins_with("--wave2-check="):  # redesign С-7, С-14, С-10, Б-6 look check
			var w2: Node = (load("res://tests/integration/run/wave2_check_driver.gd") as GDScript).new()
			w2.set("out_dir", a.trim_prefix("--wave2-check="))
			add_child(w2)
		elif a.begins_with("--gods3-check="):  # redesign С-13, Н-6, С-11 look check
			var g3: Node = (load("res://tests/integration/gods/gods3_check_driver.gd") as GDScript).new()
			g3.set("out_dir", a.trim_prefix("--gods3-check="))
			add_child(g3)
		elif a.begins_with("--meet-check="):  # redesign У-11, БС-5, Н-5
			var mc: Node = (load("res://tests/integration/run/meet_check_driver.gd") as GDScript).new()
			mc.set("out_dir", a.trim_prefix("--meet-check="))
			add_child(mc)
		elif a.begins_with("--crossroads-check="):
			var xc: Node = (load("res://tests/integration/run/crossroads_check_driver.gd") as GDScript).new()
			xc.set("out_dir", a.trim_prefix("--crossroads-check="))
			add_child(xc)
		elif a.begins_with("--flare-check="):
			var fc: Node = (load("res://tests/integration/amulet/flare_check_driver.gd") as GDScript).new()
			fc.set("out_dir", a.trim_prefix("--flare-check="))
			add_child(fc)
		elif a.begins_with("--light-check="):  # CD-1/2/3/7, with --tier=N
			var ltc: Node = (load("res://tests/integration/amulet/light_check_driver.gd") as GDScript).new()
			ltc.set("out_dir", a.trim_prefix("--light-check="))
			add_child(ltc)
		elif a.begins_with("--dark-audio-check="):  # run with --room=1 (a legacy room)
			var dac: Node = (load("res://tests/integration/amulet/dark_audio_check_driver.gd") as GDScript).new()
			dac.set("out_dir", a.trim_prefix("--dark-audio-check="))
			add_child(dac)
		elif a.begins_with("--duo-check="):  # ТЗ SD-01, SD-05; run with --room=1 (a legacy room)
			var duc: Node = (load("res://tests/integration/gods/duo_check_driver.gd") as GDScript).new()
			duc.set("out_dir", a.trim_prefix("--duo-check="))
			add_child(duc)
		elif a.begins_with("--weapon-check="):
			var wc: Node = (load("res://tests/integration/loot/weapon_check_driver.gd") as GDScript).new()
			wc.set("out_dir", a.trim_prefix("--weapon-check="))
			add_child(wc)
		elif a.begins_with("--weapons-check="):  # ТЗ GD-04 own movesets; run with --room=1
			var wmc: Node = (load("res://tests/integration/loot/weapons_moves_check_driver.gd") as GDScript).new()
			wmc.set("out_dir", a.trim_prefix("--weapons-check="))
			add_child(wmc)
		elif a.begins_with("--finisher-check="):
			var fnc: Node = (load("res://tests/integration/enemies/finisher_check_driver.gd") as GDScript).new()
			fnc.set("out_dir", a.trim_prefix("--finisher-check="))
			add_child(fnc)
		elif a.begins_with("--finisher-film="):  # the finisher scenes filmed frame by frame (2026-12-01)
			var ffd: Node = (load("res://tests/integration/enemies/finisher_film_driver.gd") as GDScript).new()
			ffd.set("out_dir", a.trim_prefix("--finisher-film="))
			add_child(ffd)
		elif a.begins_with("--boss-intro-check="):  # the boss intro dialogue box (2026-12-01)
			var bic: Node = (load("res://tests/integration/enemies/boss_intro_check_driver.gd") as GDScript).new()
			bic.set("out_dir", a.trim_prefix("--boss-intro-check="))
			add_child(bic)
		elif a.begins_with("--uptime-probe="):  # balance pass 5: boss uptime probe
			var up: Node = (load("res://tests/integration/qa/uptime_probe_driver.gd") as GDScript).new()
			up.set("out_dir", a.trim_prefix("--uptime-probe="))
			add_child(up)
		elif a.begins_with("--boss-fight="):
			var bf: Node = (load("res://tests/integration/enemies/boss_fight_check_driver.gd") as GDScript).new()
			bf.set("out_dir", a.trim_prefix("--boss-fight="))
			add_child(bf)
		elif a.begins_with("--phase-fx-check="):  # boss phase change: immunity + own motif
			var pfx: Node = (load("res://tests/integration/enemies/phase_fx_check_driver.gd") as GDScript).new()
			pfx.set("out_dir", a.trim_prefix("--phase-fx-check="))
			add_child(pfx)
		elif a.begins_with("--boss-fx-check="):  # painted boss projectiles and effects (FX_ORDER.md)
			var bfx: Node = (load("res://tests/integration/enemies/boss_fx_check_driver.gd") as GDScript).new()
			bfx.set("out_dir", a.trim_prefix("--boss-fx-check="))
			add_child(bfx)
		elif a.begins_with("--hpbar-shots="):  # painted hp bars, user 2026-12-02
			var hbs: Node = (load("res://tests/integration/ui/hp_bar_shots_driver.gd") as GDScript).new()
			hbs.set("out_dir", a.trim_prefix("--hpbar-shots="))
			add_child(hbs)
		elif a.begins_with("--miniboss-check="):  # redesign БС-1
			var mbc: Node = (load("res://tests/integration/enemies/miniboss_check_driver.gd") as GDScript).new()
			mbc.set("out_dir", a.trim_prefix("--miniboss-check="))
			add_child(mbc)
		elif a.begins_with("--boss-check="):
			var bc: Node = (load("res://tests/integration/enemies/boss_check_driver.gd") as GDScript).new()
			bc.set("out_dir", a.trim_prefix("--boss-check="))
			add_child(bc)
		elif a.begins_with("--knight-check="):
			var knc: Node = (load("res://tests/integration/enemies/knight_check_driver.gd") as GDScript).new()
			knc.set("out_dir", a.trim_prefix("--knight-check="))
			add_child(knc)
		elif a.begins_with("--limb-check="):
			var lmc: Node = (load("res://tests/integration/enemies/limb_check_driver.gd") as GDScript).new()
			lmc.set("out_dir", a.trim_prefix("--limb-check="))
			add_child(lmc)
		elif a.begins_with("--parry-check="):
			var pcc: Node = (load("res://tests/integration/enemies/parry_check_driver.gd") as GDScript).new()
			pcc.set("out_dir", a.trim_prefix("--parry-check="))
			add_child(pcc)
		elif a.begins_with("--bestiary-check="):
			var bsc: Node = (load("res://tests/integration/enemies/bestiary_check_driver.gd") as GDScript).new()
			bsc.set("out_dir", a.trim_prefix("--bestiary-check="))
			add_child(bsc)
		elif a.begins_with("--lore-check="):
			var lrc: Node = (load("res://tests/integration/enemies/lore_check_driver.gd") as GDScript).new()
			lrc.set("out_dir", a.trim_prefix("--lore-check="))
			add_child(lrc)
		elif a.begins_with("--frost-check="):
			var fsc: Node = (load("res://tests/integration/enemies/frost_check_driver.gd") as GDScript).new()
			fsc.set("out_dir", a.trim_prefix("--frost-check="))
			add_child(fsc)
		elif a.begins_with("--outfit-check="):
			var oc: Node = (load("res://tests/integration/hero/outfit_check_driver.gd") as GDScript).new()
			oc.set("out_dir", a.trim_prefix("--outfit-check="))
			add_child(oc)
		elif a.begins_with("--hero-v2-check="):
			var hv: Node = (load("res://tests/integration/hero/hero_v2_check_driver.gd") as GDScript).new()
			hv.set("out_dir", a.trim_prefix("--hero-v2-check="))
			add_child(hv)
		elif a.begins_with("--hero-shots="):
			var hs: Node = (load("res://tests/integration/hero/hero_shots_driver.gd") as GDScript).new()
			hs.set("out_dir", a.trim_prefix("--hero-shots="))
			add_child(hs)
		elif a.begins_with("--level-check="):
			var lc: Node = (load("res://tests/integration/run/level_check_driver.gd") as GDScript).new()
			lc.set("out_dir", a.trim_prefix("--level-check="))
			add_child(lc)
		elif a.begins_with("--encounter-check="):
			var ec: Node = (load("res://tests/integration/world/encounter_check_driver.gd") as GDScript).new()
			ec.set("out_dir", a.trim_prefix("--encounter-check="))
			add_child(ec)
		elif a.begins_with("--late-chunks-check="):  # GD-06: rooms mode on tiers 4-5
			var lcc: Node = (load("res://tests/integration/world/late_chunks_check_driver.gd") as GDScript).new()
			lcc.set("out_dir", a.trim_prefix("--late-chunks-check="))
			add_child(lcc)
		elif a.begins_with("--features-check="):  # redesign У-8, У-13, У-10, А-10
			var ftc: Node = (load("res://tests/integration/world/features_check_driver.gd") as GDScript).new()
			ftc.set("out_dir", a.trim_prefix("--features-check="))
			add_child(ftc)
		elif a.begins_with("--overlap-check="):  # build check 2026-12-02: HUD, menu, base after death
			var olc: Node = (load("res://tests/integration/ui/overlap_check_driver.gd") as GDScript).new()
			olc.set("out_dir", a.trim_prefix("--overlap-check="))
			add_child(olc)
		elif a.begins_with("--ux-check="):  # ux-designer ТЗ UX-2/3/7/8 screenshots
			var uxc: Node = (load("res://tests/integration/ui/ux_check_driver.gd") as GDScript).new()
			uxc.set("out_dir", a.trim_prefix("--ux-check="))
			add_child(uxc)
		elif a.begins_with("--rescue-check="):  # found NPCs (rescue.json)
			var rsc: Node = (load("res://tests/integration/base/rescue_check_driver.gd") as GDScript).new()
			rsc.set("out_dir", a.trim_prefix("--rescue-check="))
			add_child(rsc)
		elif a.begins_with("--lobby-check="):  # the Застава look and dialogue portraits
			var lbc: Node = (load("res://tests/integration/base/lobby_check_driver.gd") as GDScript).new()
			lbc.set("out_dir", a.trim_prefix("--lobby-check="))
			add_child(lbc)
		elif a.begins_with("--base-check="):
			var bc: Node = (load("res://tests/integration/base/base_check_driver.gd") as GDScript).new()
			bc.set("out_dir", a.trim_prefix("--base-check="))
			add_child(bc)
		elif a.begins_with("--legacy-check="):
			var lgc: Node = (load("res://tests/integration/base/legacy_check_driver.gd") as GDScript).new()
			lgc.set("out_dir", a.trim_prefix("--legacy-check="))
			add_child(lgc)
		elif a.begins_with("--vis-shots="):
			var vs: Node = (load("res://tests/integration/visual/vis_shots_driver.gd") as GDScript).new()
			vs.set("out_dir", a.trim_prefix("--vis-shots="))
			add_child(vs)
		elif a.begins_with("--story-check="):
			var sc: Node = (load("res://tests/integration/story/story_check_driver.gd") as GDScript).new()
			sc.set("out_dir", a.trim_prefix("--story-check="))
			add_child(sc)
		elif a.begins_with("--finale-check="):  # redesign Н-1 / Н-3
			var fnl: Node = (load("res://tests/integration/story/finale_check_driver.gd") as GDScript).new()
			fnl.set("out_dir", a.trim_prefix("--finale-check="))
			add_child(fnl)
		elif a.begins_with("--death-story-check="):  # ТЗ narrative N-1/N-3/N-6
			var dsc: Node = (load("res://tests/integration/story/death_story_check_driver.gd") as GDScript).new()
			dsc.set("out_dir", a.trim_prefix("--death-story-check="))
			add_child(dsc)
		elif a.begins_with("--needle-check="):  # narrative N-4 / LD-3: the needle, live
			var ndc: Node = (load("res://tests/integration/story/needle_real_check.gd") as GDScript).new()
			ndc.set("out_dir", a.trim_prefix("--needle-check="))
			add_child(ndc)
		elif a.begins_with("--navi-story-check="):  # story-layers §6: the navi scenes
			var nsc: Node = (load("res://tests/integration/story/navi_story_check_driver.gd") as GDScript).new()
			nsc.set("out_dir", a.trim_prefix("--navi-story-check="))
			add_child(nsc)
		elif a.begins_with("--run-check="):
			var rc: Node = (load("res://tests/integration/run/run_check_driver.gd") as GDScript).new()
			rc.set("out_dir", a.trim_prefix("--run-check="))
			add_child(rc)
		elif a.begins_with("--loot-check="):  # loot-and-chests: chests, motes, beams
			var ltk: Node = (load("res://tests/integration/loot/loot_check_driver.gd") as GDScript).new()
			ltk.set("out_dir", a.trim_prefix("--loot-check="))
			add_child(ltk)
		elif a.begins_with("--level2-check="):
			var l2: Node = (load("res://tests/integration/run/level2_check_driver.gd") as GDScript).new()
			l2.set("out_dir", a.trim_prefix("--level2-check="))
			add_child(l2)
		elif a.begins_with("--navi-check="):  # Витки run laws (with --navi=N)
			var nc: Node = (load("res://tests/integration/run/navi_check_driver.gd") as GDScript).new()
			nc.set("out_dir", a.trim_prefix("--navi-check="))
			add_child(nc)
		elif a.begins_with("--chase-check="):  # platform chase of ordinary walkers (enemy-platform-chase.md)
			var chk: Node = (load("res://tests/integration/enemies/platform_chase_check_driver.gd") as GDScript).new()
			chk.set("out_dir", a.trim_prefix("--chase-check="))
			add_child(chk)
		elif a.begins_with("--navi-late-check="):  # Витки laws 13/16/18/20 + mini-boss moves (with --navi=N)
			var nl: Node = (load("res://tests/integration/run/navi_late_check_driver.gd") as GDScript).new()
			nl.set("out_dir", a.trim_prefix("--navi-late-check="))
			add_child(nl)
		elif a.begins_with("--route-check="):  # TZ GD-01 / LD-4: the route choice, both orders
			var rtc: Node = (load("res://tests/integration/run/route_check_driver.gd") as GDScript).new()
			rtc.set("out_dir", a.trim_prefix("--route-check="))
			add_child(rtc)
		elif a.begins_with("--arena-exit-check="):  # Водяной dead end (2026-11-30): exits after every finisher
			var aec: Node = (load("res://tests/integration/run/arena_exit_check_driver.gd") as GDScript).new()
			aec.set("out_dir", a.trim_prefix("--arena-exit-check="))
			add_child(aec)
		elif a.begins_with("--room-frame-check="):  # audit 2026-11-30: the hero in frame in every tall library room
			var rfc: Node = (load("res://tests/integration/run/room_frame_check_driver.gd") as GDScript).new()
			rfc.set("out_dir", a.trim_prefix("--room-frame-check="))
			add_child(rfc)
		elif a.begins_with("--texture-audit-shots="):  # texture audit 2026-12-08: Midjourney art for the stand-ins
			var tas: Node = (load("res://tests/integration/world/texture_audit_shot_driver.gd") as GDScript).new()
			tas.set("out_dir", a.trim_prefix("--texture-audit-shots="))
			add_child(tas)
		elif a.begins_with("--location-bugs-shots="):  # evidence of the location bug fixes 2026-12-08
			var lbs: Node = (load("res://tests/integration/world/location_bugs_shot_driver.gd") as GDScript).new()
			lbs.set("out_dir", a.trim_prefix("--location-bugs-shots="))
			add_child(lbs)
		elif a.begins_with("--decor-check="):  # location bugs 2026-12-08: dress, idols, curios, drops, labels in place
			var dcc: Node = (load("res://tests/integration/world/decor_check_driver.gd") as GDScript).new()
			dcc.set("out_dir", a.trim_prefix("--decor-check="))
			add_child(dcc)
		elif a.begins_with("--arrival-check="):  # owner bugs 2026-12-02: hero out of a gate inside the Хозяин, chests in the air / over houses
			var arr: Node = (load("res://tests/integration/run/arrival_check_driver.gd") as GDScript).new()
			arr.set("out_dir", a.trim_prefix("--arrival-check="))
			add_child(arr)
		elif a.begins_with("--mbrun-check="):  # redesign БС-1: door, trophy, share
			var mbr: Node = (load("res://tests/integration/run/miniboss_run_check_driver.gd") as GDScript).new()
			mbr.set("out_dir", a.trim_prefix("--mbrun-check="))
			add_child(mbr)
		elif a.begins_with("--feel-check="):  # redesign А-3 / А-2b / А-6
			var fl: Node = (load("res://tests/integration/vfx/feel_check_driver.gd") as GDScript).new()
			fl.set("out_dir", a.trim_prefix("--feel-check="))
			add_child(fl)
		elif a.begins_with("--grudge-check="):  # redesign Н-8 / И-7
			var gk: Node = (load("res://tests/integration/run/grudge_check_driver.gd") as GDScript).new()
			gk.set("out_dir", a.trim_prefix("--grudge-check="))
			add_child(gk)
		elif a.begins_with("--aim-check="):
			var ac: Node = (load("res://tests/integration/loot/aim_check_driver.gd") as GDScript).new()
			ac.set("out_dir", a.trim_prefix("--aim-check="))
			add_child(ac)
		elif a.begins_with("--sub-fx-check="):  # secondary weapons and the hand swap, look
			var sfx: Node = (load("res://tests/integration/loot/sub_fx_check_driver.gd") as GDScript).new()
			sfx.set("out_dir", a.trim_prefix("--sub-fx-check="))
			add_child(sfx)
		elif a.begins_with("--vfx-check="):
			var vxc: Node = (load("res://tests/integration/vfx/vfx_check_driver.gd") as GDScript).new()
			vxc.set("out_dir", a.trim_prefix("--vfx-check="))
			add_child(vxc)
		elif a.begins_with("--perf-check="):
			var pfc: Node = (load("res://tests/integration/perf/perf_check_driver.gd") as GDScript).new()
			pfc.set("out_dir", a.trim_prefix("--perf-check="))
			add_child(pfc)
		elif a.begins_with("--bg-check="):
			var bgc: Node = (load("res://tests/integration/visual/bg_check_driver.gd") as GDScript).new()
			bgc.set("out_dir", a.trim_prefix("--bg-check="))
			add_child(bgc)
		elif a.begins_with("--sky-check="):
			var skc: Node = (load("res://tests/integration/visual/sky_check_driver.gd") as GDScript).new()
			skc.set("out_dir", a.trim_prefix("--sky-check="))
			add_child(skc)
		elif a.begins_with("--cam-check="):  # camera follow + fog wave discs (owner 2026-11-30)
			var cmc: Node = (load("res://tests/integration/camera/cam_check_driver.gd") as GDScript).new()
			cmc.set("out_dir", a.trim_prefix("--cam-check="))
			add_child(cmc)
		elif a.begins_with("--seal-check="):
			var slc: Node = (load("res://tests/integration/visual/seal_check_driver.gd") as GDScript).new()
			slc.set("out_dir", a.trim_prefix("--seal-check="))
			add_child(slc)
		elif a.begins_with("--menu-check="):
			var mc: Node = (load("res://tests/integration/core/menu_check_driver.gd") as GDScript).new()
			mc.set("out_dir", a.trim_prefix("--menu-check="))
			add_child(mc)
		elif a.begins_with("--surface-shots="):
			var ssd: Node = (load("res://tests/integration/world/surface_shot_driver.gd") as GDScript).new()
			ssd.set("out_dir", a.trim_prefix("--surface-shots="))
			add_child(ssd)
		elif a.begins_with("--izba-shots="):
			var izd: Node = (load("res://tests/integration/world/izba_shot_driver.gd") as GDScript).new()
			izd.set("out_dir", a.trim_prefix("--izba-shots="))
			add_child(izd)
		elif a.begins_with("--preload-check="):
			var plc: Node = (load("res://tests/integration/world/preload_check_driver.gd") as GDScript).new()
			plc.set("out_dir", a.trim_prefix("--preload-check="))
			add_child(plc)
		elif a.begins_with("--gate-check="):
			var gtc: Node = (load("res://tests/integration/base/gate_check_driver.gd") as GDScript).new()
			gtc.set("out_dir", a.trim_prefix("--gate-check="))
			add_child(gtc)
		elif a.begins_with("--pryakha-check="):
			var prc: Node = (load("res://tests/integration/base/pryakha_check_driver.gd") as GDScript).new()
			prc.set("out_dir", a.trim_prefix("--pryakha-check="))
			add_child(prc)
		elif a.begins_with("--stub-tour="):
			var stour: Node = (load("res://tests/integration/qa/stub_tour_driver.gd") as GDScript).new()
			stour.set("out_dir", a.trim_prefix("--stub-tour="))
			add_child(stour)
		elif a.begins_with("--late-shots="):
			var lsd: Node = (load("res://tests/integration/world/late_levels_shot_driver.gd") as GDScript).new()
			lsd.set("out_dir", a.trim_prefix("--late-shots="))
			add_child(lsd)
		elif a.begins_with("--ld9-shots="):
			var l9: Node = (load("res://tests/integration/world/ld9_art_shot_driver.gd") as GDScript).new()
			l9.set("out_dir", a.trim_prefix("--ld9-shots="))
			add_child(l9)
		elif a.begins_with("--look-check="):
			var lkc: Node = (load("res://tests/integration/visual/look_check_driver.gd") as GDScript).new()
			lkc.set("out_dir", a.trim_prefix("--look-check="))
			add_child(lkc)
		elif a.begins_with("--execution-check="):
			var exc: Node = (load("res://tests/integration/combat/execution_check_driver.gd") as GDScript).new()
			exc.set("out_dir", a.trim_prefix("--execution-check="))
			add_child(exc)
		elif a.begins_with("--l10n-check="):  # redesign Т-12 / И-12 English screens
			var l10n: Node = (load("res://tests/integration/l10n/l10n_check_driver.gd") as GDScript).new()
			l10n.set("out_dir", a.trim_prefix("--l10n-check="))
			add_child(l10n)
		elif a.begins_with("--settings-check="):
			var stc: Node = (load("res://tests/integration/core/settings_check_driver.gd") as GDScript).new()
			stc.set("out_dir", a.trim_prefix("--settings-check="))
			add_child(stc)
		elif a.begins_with("--selftest-error-check="):  # TD-01: harness self-test, raises a script error
			var sec: Node = (load("res://tests/integration/core/selftest_error_check_driver.gd") as GDScript).new()
			sec.set("out_dir", a.trim_prefix("--selftest-error-check="))
			add_child(sec)
	for a in OS.get_cmdline_user_args():  # TD-01: the watchdog of a scenario check (run_checks.sh)
		if a.begins_with("--watchdog="):
			add_child((load("res://tests/integration/check_watchdog.gd") as GDScript).new())

## Starts the game proper: the run director, then (new save) the difficulty
## choice and the prologue, then RunDirector.begin (the base, or a run under a check).
## `daily` > 0 starts the «Нить дня» run of that day seed instead (GD-09).
func _launch(daily: int = 0) -> void:
	director = RunDirector.new()
	director.world = self
	director.game = get_node("/root/Game")
	director.daily_seed = daily
	add_child(director)
	var args := OS.get_cmdline_user_args()
	var has_run: bool = director.game.run != null
	var go := func() -> void:
		if wants_prologue(args, director.game.meta, has_run):
			start_prologue()
		else:
			director.begin.call_deferred()
	if wants_difficulty_choice(args, director.game.meta, has_run) and not bool(Difficulty.table().get("ask_on_new_save", false)):
		# Redesign И-3: no difficulty screen on a new save, «Былина» at once.
		director.game.set_difficulty(String(Difficulty.table().get("default", Difficulty.DEFAULT)))
		go.call()
	elif wants_difficulty_choice(args, director.game.meta, has_run):
		var dc := DifficultyChoiceScreen.new()
		dc.chosen.connect(func(id: String) -> void:
			director.game.set_difficulty(id)
			go.call())
		show_screen.call_deferred(dc, 40)
	else:
		go.call()

## True when a launch opens the main menu first: a normal start (no --save=,
## no check, demo or --skip-menu flag). Pure (tested).
static func wants_main_menu(args: PackedStringArray, save_from_args: bool) -> bool:
	if save_from_args and not args.has("--menu-slots"):
		return false
	for a in args:
		if a.begins_with("--menu-check="):
			continue
		if a.contains("-check=") or a.begins_with("--demo=") or a == "--skip-menu":
			return false
	return true

## Moves the weapon panel right of the amulet meter when larger text (UX-1)
## makes «Вспышка 0%» wider than the gap.
func _place_text_hud() -> void:
	if weapon_hud:
		# RW-13 (visual-audit 2026-12-02): clear both meter lines, the wider
		# «L — Вспышка» one included.
		weapon_hud.position.x = maxf(HUD_WEAPON_POS.x, HUD_RING_POS.x + maxf(AmuletHud.meter_right(), AmuletHud.text_box().end.x) + 16.0)

## `--base-view`: the base yard «Застава» alone (stations, no run, no save
## written), for art screenshots (production/qa/evidence/art3d-pipeline.md).
func _base_view() -> void:
	var w := float(Tune.table("base").get("width", 2700))
	start_room({ "w": w, "plats": [], "packs": [], "portal": false, "base": true })
	var b := (load("res://scenes/base/base.tscn") as PackedScene).instantiate() as Base
	add_child(b)
	b.setup(self, get_node("/root/Game").get("meta") as MetaState)

## True when the run mode starts with the prologue (prologue-and-endings §1):
## a new save (no prologue_seen, no finished run, no saved run) and no check
## flag — checks never wait on it — except --story-check, which plays it.
static func wants_prologue(args: PackedStringArray, meta: MetaState, has_run: bool) -> bool:
	for a in args:
		if a.begins_with("--story-check="):
			return true
		if a.contains("-check=") and not a.begins_with("--menu-check="):
			return false
	return not meta.story.flags.has("prologue_seen") and meta.runs == 0 and not has_run

## True when the run mode asks for the difficulty first (GDD difficulty §3.2):
## a new save (difficulty never picked, no finished run, no saved run) and no
## check or demo flag. Checks keep «Былина».
static func wants_difficulty_choice(args: PackedStringArray, meta: MetaState, has_run: bool) -> bool:
	for a in args:
		if (a.contains("-check=") and not a.begins_with("--menu-check=")) or a.begins_with("--demo="):
			return false
	return meta.difficulty == "" and meta.runs == 0 and not has_run

## Plays the Prologue, then writes the save and starts the run.
func start_prologue() -> Prologue:
	var pr := Prologue.new()
	pr.world = self
	scene_node = pr
	pr.meta = director.game.meta
	pr.finished.connect(func() -> void:
		director.game.write_save()
		director.begin.call_deferred())
	add_child(pr)
	return pr

## Clears the level and builds room number room_k of location tier. The run
## passes its own `layout` and the room stream `p_rng` (RunRng.for_room, already
## used by the generator); without them the old seed formula is used.
func start_room(layout: Dictionary = {}, p_rng: RandomNumberGenerator = null) -> void:
	_clear_room()
	var rng := p_rng
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.seed = seed_value * 1000 + tier * 100 + room_k
	if layout.is_empty():
		# Legacy check modes only (the run passes its layout): old layout without the
		# BUG-0004 safe start zone, so their recorded logs (--demo) stay comparable.
		layout = RoomGen.generate(rng, room_k, tier, Tune.data, false)
	# Location look (art-bible §4.1, locations.json "look" / "time");
	# layout "look_tier" borrows another location's look (the prologue's bridge).
	var loc: Dictionary = RunRoute.row(int(layout.get("look_tier", tier)))
	room = Room.new()
	room.look = loc.get("look", {})
	var vis := visuals_for(layout, room.look, loc)
	room.vis = vis
	time_of_day = String(vis.get("time", TimeOfDay.DEFAULT))
	surface = true
	RenderingServer.set_default_clear_color(clear_color(vis, room.look))
	add_child(room)
	room.build(layout)
	# Art slice (design/art/visual-upgrade-plan.md): pre-rendered enemy skins always;
	# the slice's own backdrop dressing only with --art-slice (the swamp's Blender
	# layers come through Backdrop / visuals.json "tex").
	for c in get_children():
		if c is ArtSlice:
			c.queue_free()
	var art := ArtSlice.new()
	art.room = room
	art.full = OS.get_cmdline_user_args().has("--art-slice")
	add_child(art)
	# Sleeping packs of the location roster (enemies-and-elites §3.3, room-generation §3.5).
	var table := Tune.table("enemies")
	var fly_y: Array = Tune.get_value("flyer_spawn_y")
	var ros := EnemyRoster.for_tier(tier, Tune.table("locations"), Tune.data)
	# Bestiary §3.6-3.7: a location with `intro` opens kinds by room and caps roles;
	# Болотница lies on the room's bog markers, in packs only when there are none.
	var intro: Dictionary = ros.intro
	var bogs: Array = layout.get("bogs", [])
	var bog_kind := EnemyRoster.spot_kind(intro, table, "bog")
	var bog_open := bog_kind != "" and int(intro[bog_kind]) <= room_k
	_threat_left.clear()
	var wander := _wander_ctx(rng.seed) if not (bool(layout.get("lair", false)) or bool(layout.get("haven", false)) or bool(layout.get("base", false))) else {}
	for i in layout.packs.size():
		var pack: Array = layout.packs[i]
		var kinds: Array[String] = EnemyRoster.pack_kinds_intro(rng, pack.size(), i, room_k, tier, intro, table, Tune.data, not bogs.is_empty()) \
			if not intro.is_empty() else EnemyRoster.pack_kinds(rng, pack.size(), i, room_k, tier, ros.roster, ros.late, table, Tune.data)
		if layout.has("chunks"):
			var el: Array = []
			for j in kinds.size():
				if [i, j] in (layout.get("elites", []) as Array):
					el.append(j)
			var tk: Array = (layout.get("traps", []) as Array).map(func(tr: Dictionary) -> String: return String(tr.kind))
			kinds.resize(_threat_cut(kinds, el, -1, tier, room_k, tk))
		var wel: Array = []
		for j in kinds.size():
			if [i, j] in (layout.get("elites", []) as Array):
				wel.append(j)
		_wander_into(wander, kinds, wel, -1)
		for j in kinds.size():
			var e := EnemyRoster.make(kinds[j])
			# Elites (enemies-and-elites §3.6): the layout picks who, the mark fits the kind.
			if [i, j] in (layout.get("elites", []) as Array):
				e.mark = EliteMarks.pick(rng, kinds[j], Tune.data)
				e.mark2 = NaviRunLaws.second_mark(rng, kinds[j], e.mark, Navi.level, Navi.table(), Tune.data)  # law 14
			var y := Tune.f("ground_y")
			if bool(table[kinds[j]].get("flies", false)):
				y = rng.randf_range(float(fly_y[0]), float(fly_y[1]))
			spawn_enemy(e, Vector2(pack[j], y), i, true, rng.randi())
	if bog_open:
		for bi in mini(bogs.size(), int(Tune.f("bog_max"))):
			var b := EnemyRoster.make(bog_kind)
			b.set("in_bog", true)
			spawn_enemy(b, bogs[bi], (layout.packs as Array).size() + 60 + bi, true, rng.randi())
	# Bestiary §3.4, §3.7 item 5, edge case 16: Сосульники hang on the ceiling markers only.
	var ceil_kind := EnemyRoster.spot_kind(intro, table, "ceiling")
	if ceil_kind != "" and int(intro[ceil_kind]) <= room_k:
		var ceils: Array = layout.get("ceilings", [])
		for ci in mini(ceils.size(), int(Tune.f("ceiling_max"))):
			spawn_enemy(EnemyRoster.make(ceil_kind), ceils[ci], (layout.packs as Array).size() + 70 + ci, true, rng.randi())
	_spawn_props(layout, rng)
	_add_hero(loc, vis, Vector2(Tune.f("hero_spawn_x"), Tune.f("ground_y")),
		Rect2i(0, mini(-400, int(float(layout.get("top", 0.0)) - 40.0)), int(layout.w), int(Tune.f("ground_y") + 220) - mini(-400, int(float(layout.get("top", 0.0)) - 40.0))))
	_add_navi_run(layout)

## The hero (keeps the amulet charge), the camera with its limits `lim`, the HUD,
## the ward and the room air. Shared by start_room() and start_level().
func _add_hero(loc: Dictionary, vis: Dictionary, at: Vector2, lim: Rect2i) -> void:
	var keep_charge := player.amulet.charge if player and is_instance_valid(player) and player.amulet else 0.0
	player = Player.new()
	player.world = self
	player.amulet = Amulet.make(amulet_id, Tune.data, {}, 1, first_run)
	player.build = build
	player.weapon = arm
	player.sub = sub_arm
	player.hands = HandSwap.make(Tune.data)
	player.hands.spare = spare_arm
	player.roll_rng.seed = seed_value * 31 + tier * 7 + room_k
	player.weapon_changed.connect(func(slot: String) -> void:
		if slot == Weapon.SUB:
			sub_arm = player.sub
		else:
			arm = player.weapon
			spare_arm = player.hands.spare)
	# The charge stays between rooms of one location (amulet-and-flare §3.1).
	player.amulet.charge = minf(keep_charge, player.amulet.cap)
	player.position = at
	clear_arrival(at)  # no enemy, boss or Хозяин on top of the hero's start
	add_child(player)
	if not hero_armor.is_empty():
		ShopRules.dress(player.visual, hero_armor, Tune.table("armor"))
	cam = Camera2D.new()
	# CameraFollow places the camera in world space (top_level): no engine
	# limits, drag or smoothing, which held the hero at the frame edge.
	cam.top_level = true
	cam_follow = CameraFollow.new(Tune.table("visuals").get("camera", {}))
	cam_follow.bounds = Rect2(lim)
	cam_follow.center = at
	# ADR-0004: the screen is 1920x1080 but the world stays in prototype units;
	# zoom maps them, so the view shows 1280x720 units on 16:9 (more width on 21:9).
	# camera_view_zoom (owner 2026-12-01, visual mock-up): the view comes closer
	# on top of the art scale camera_zoom, so the world shows less but bigger.
	cam.zoom = Vector2.ONE * Tune.f("camera_zoom") * view_zoom()
	player.add_child(cam)
	cam.offset = CAM_OFFSET
	add_child(PostFx.make(VisualLook.post(vis.get("post", {}))))
	var layer := CanvasLayer.new()
	layer.layer = PostFx.LAYER + 1
	hud = Label.new()
	hud.visible = debug_hud
	hud.position = HUD_MARGIN
	UiFont.size_to(hud, HUD_FONT_SIZE)
	layer.add_child(hud)
	amulet_hud = AmuletHud.new()
	amulet_hud.amulet = player.amulet
	amulet_hud.position = HUD_RING_POS
	layer.add_child(amulet_hud)
	var warn := OffscreenWarn.new()  # arrows for wind-ups beyond the frame
	layer.add_child(warn)
	hero_bars = HeroBars.new()
	hero_bars.hero = player
	hero_bars.position = HUD_BARS_POS
	layer.add_child(hero_bars)
	weapon_hud = WeaponHud.new()
	weapon_hud.hero = player
	weapon_hud.position = HUD_WEAPON_POS
	layer.add_child(weapon_hud)
	_place_text_hud()
	var st := get_node_or_null("/root/Settings")
	if st and not st.changed.is_connected(_place_text_hud):  # _add_hero runs again on a room restart
		st.changed.connect(_place_text_hud)
	var bb := BuildBar.new()  # И-4: rune slots flash in the god's colour
	bb.name = "BuildBar"
	bb.hero = player
	bb.position = HUD_BUILD_POS
	layer.add_child(bb)
	run_hud = RunHud.new()
	run_hud.get_run = func() -> RunState: return director.run if director and director.phase != "base" else null
	run_hud.get_bank = func() -> int: return int(get_node("/root/Game").meta.embers) if has_node("/root/Game") else -1
	run_hud.get_meta_state = func() -> MetaState: return get_node("/root/Game").meta if has_node("/root/Game") else null
	run_hud.position = HUD_RUN_POS
	run_hud.base_pos = HUD_RUN_POS
	run_hud.get_lift = func() -> float: return hero_bars.lift if is_instance_valid(hero_bars) else 0.0
	layer.add_child(run_hud)
	loot_card = LootCard.new()  # loot-and-chests §3.4: the weapon comparison, off the fight
	loot_card.hero = player
	var lc: Array = (Tune.table("loot").get("card", {}) as Dictionary).get("pos", [30, 360])
	loot_card.position = Vector2(float(lc[0]), float(lc[1]))
	layer.add_child(loot_card)
	add_child(layer)
	hud_layer = layer
	ward = Ward.new()  # «Оберег богов»: the amulet's ward radius, no darkness (owner 2026-11-30)
	ward.world = self
	ward.ash_level = Ash.dark()  # Пепел «Навь гуще»
	ward.edge = Color(String((loc.get("look", {}) as Dictionary).get("edge", "#4f6d5c")))
	add_child(ward)
	var dark_audio := DarkAudio.new()  # З-4/З-7/З-11: lives and dies with the room's ward
	dark_audio.world = self
	ward.add_child(dark_audio)
	nav_light = NavLight.new()
	nav_light.world = self
	add_child(nav_light)
	light_aura = LightAura.new()
	light_aura.world = self
	light_aura.add_to_group(LEVEL_SCOPED)  # one per room: it piled up level after level (FPS, bug 14)
	add_child(light_aura)
	atmosphere = Atmosphere.new()
	atmosphere.world = self
	atmosphere.vis = vis
	atmosphere.dust = Color(String((vis.get("terrain", {}) as Dictionary).get("rim", "#8a7a60")))
	add_child(atmosphere)
	# Ambient light level (visuals.json "ambient"): a CanvasModulate so the amulet's
	# PointLight2D shades the normal-mapped sprites instead of blowing them out.
	if vis.has("ambient"):
		var cm := CanvasModulate.new()
		cm.color = Color(String(vis.ambient))
		atmosphere.add_child(cm)

## Group of world children that belong to one level and go with it
## (location bugs 2026-12-08: a curio of the last level stood on in the rock
## of the next one).
const LEVEL_SCOPED: StringName = &"level_scoped"

## Frees everything of the current room (room, hero, enemies, props, HUD layers).
func _clear_room() -> void:
	wanderers.clear()
	for c in get_children():
		if c.name == "FpsLayer" or c is DevConsole:
			continue
		if c is Room or c is Player or c is Enemy or c is EnemyShot or c is Camera2D or c is CanvasLayer \
				or c is Flare or c is Ward or c is Door or c is RewardOrb or c is WeaponDrop or c is HeroShot \
				or c is Chest or c is Trap or c is FireTrail or c is KnightReward or c is Atmosphere or c is ArtSlice \
				or c is LevelFlow or c is Seal or c is BreakableWall or c is NavLight or c is Brazier or c is NaviRun \
				or c.is_in_group(LateHazards.GROUP) or c.is_in_group(LEVEL_SCOPED):
			if c is Enemy:
				c.remove_from_group("enemies")
			c.queue_free()
	level_room = null

## The visuals.json style of a room: "base" for the base yard, else the
## location's look.props ("ruins" = swamp, "forest", "frost").
## Resolved for the time of day of location row `loc` (TimeOfDay.resolve: the
## style's <key>_<time> twins, the time row's post and grade, sky_body, rays).
static func visuals_for(layout: Dictionary, look: Dictionary, loc: Dictionary = {}) -> Dictionary:
	var base := bool(layout.get("base", false))
	var key := "base" if base else String(look.get("props", "ruins"))
	var t := Tune.table("visuals")
	var tod := TimeOfDay.table()
	var time := TimeOfDay.of_loc(loc, base, tod)
	return TimeOfDay.resolve(t.get(key, t.get("ruins", {})), time, tod, VisualLook.grade(t.get("layer_grade", {})))

## Clear colour of a room: the resolved style's "clear" (time of day), else the
## location look's sky. Pure.
static func clear_color(vis: Dictionary, look: Dictionary) -> Color:
	return Color(String(vis.get("clear", look.get("sky", "#0c1418"))))

## F3 shows or hides the debug text (visual-upgrade-plan §2.8); Esc / pad Start
## opens the pause menu.
func _unhandled_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k and k.pressed and not k.echo and k.keycode == KEY_F3:
		debug_hud = not debug_hud
		if hud:
			hud.visible = debug_hud
	if PauseMenu.is_open_event(event) and can_pause():
		get_viewport().set_input_as_handled()
		open_pause()

## True when the pause menu may open: nothing else holds the paused tree, and
## the run is not between screens (summary, death, scripted scenes).
func can_pause() -> bool:
	if get_tree().paused:
		return false
	for c in get_children():
		if c is Prologue:
			return false
	if director and director.base and director.base.get("screen") != null:
		return false
	# Visual audit 2026-12-02 (layers LY-01/02): not under a door passage's
	# black or an izba fade, both drawn over the pause menu.
	if DoorPassage.busy(self) or IzbaHouse.fading(self):
		return false
	return director == null or director.phase in ["fight", "doors", "base", "reward", "clear", "level"]

## The LevelFlow of a graph-mode level, null otherwise.
func level_flow() -> LevelFlow:
	for c in get_children():
		if c is LevelFlow and not c.is_queued_for_deletion():
			return c
	return null

## Found lore (fix-plan P1-14): up to lore_per_level unread letters of this
## location (StoryRules.lore_pool), each in its own room off the entry and the
## lair gate, on a standing cell near the room centre. Own RNG (seeded from the
## level's), so the level's other draws stay as they were.
func _spawn_lore(level: Dictionary, lr: LevelRoom, meta: MetaState, lseed: int) -> void:
	var dlg := Tune.table("dialogue")
	var loc := String((dlg.get("locations", {}) as Dictionary).get(RunRoute.key(tier), ""))
	var pool := StoryRules.lore_pool(dlg.get("lore_lines", []), loc, meta.story.said, DialogueRules.title_of(meta.armor))
	if pool.is_empty():
		return
	var r := RandomNumberGenerator.new()
	r.seed = lseed ^ 0x51AB
	var rooms: Array = []
	for i in (level.rooms as Array).size():
		var rr: Dictionary = level.rooms[i]
		if not String(rr.kind) in ["entry", "lairgate", "secret", "link", "seal"] and int(rr.get("sec", 0)) > 0:  # a seal vault stays covered until opened (stubs Н14)
			rooms.append(i)
	var n := mini(int(Tune.f("lore_per_level")), mini(pool.size(), rooms.size()))
	for j in n:
		var ri: int = rooms.pop_at(r.randi_range(0, rooms.size() - 1))
		var c := LoreProp.ground_spot(lr, lr.cell_of(lr.room_rect(ri).get_center()), ri)
		var lp := LoreProp.new()
		lp.world = self
		lp.line = pool[j]
		lp.position = lr.cell_floor(c)
		lp.add_to_group(LEVEL_SCOPED)  # went on standing in the next level's rock
		add_child(lp)
		# LD-7: the minimap shows the letter once its room is open.
		level["lore"] = (level.get("lore", []) as Array) + [{ "room": ri, "c": c }]

## Opens the pause menu (above every game screen).
func open_pause() -> PauseMenu:
	var pm := PauseMenu.new()
	pm.can_quit = director != null and director.phase != "base" and director.run != null
	if director and director.game:
		pm.meta = director.game.meta  # UX-6: «Приёмы» and «Кодекс»
	var fl := level_flow()
	if fl:
		pm.on_map = func() -> void: fl.open_full_map.call_deferred()
	if director and director.run and player and is_instance_valid(player):
		pm.make_build_page = func() -> BuildPage:
			var bp := BuildPage.new()
			bp.build = player.build
			bp.weapon = player.weapon
			bp.sub = player.sub
			bp.amulet_id = amulet_id
			bp.run = director.run
			for c in get_children():  # UX-2: «Секреты n/m» lives in «Сборка» now
				if c is LevelFeatures and int(c.secrets_total) > 0:
					bp.secrets = RoomMutators.counter_text(c.secrets_found, c.secrets_total)
			return bp
	pm.quit_to_base.connect(func() -> void:
		if director and director.run:
			director.finish("quit"))
	show_screen(pm, 50)
	return pm

## Chunk-room props (room-generation §3.6, §3.10, §3.13): the knight on his
## own pack, chests, the breakable wall and the traps of its pocket.
func _spawn_props(layout: Dictionary, rng: RandomNumberGenerator) -> void:
	if float(layout.get("knight_x", -1.0)) >= 0.0:
		spawn_enemy(Knight.new(), Vector2(float(layout.knight_x), Tune.f("ground_y")), (layout.packs as Array).size() + 50, true, rng.randi())
	for c: Dictionary in layout.get("chests", []):
		var ch := Chest.new()
		ch.world = self
		ch.rich = bool(c.rich)
		ch.position = Vector2(float(c.x), float(c.y))
		add_child(ch)
	var wl: Dictionary = layout.get("wall", {})
	if not wl.is_empty():
		var bw := BreakableWall.new()
		bw.w = float(wl.w)
		bw.h = float(wl.h)
		bw.world = self
		bw.position = Vector2(float(wl.x) + float(wl.w) / 2.0, float(wl.y))
		bw.rng = RandomNumberGenerator.new()
		add_child(bw)
	# GD-06: the bridge / koschei chunks' crumbling spans, fire, vents, svetets,
	# grates, pendulums and Истуканы.
	LateHazards.spawn_chunks(self, layout.get("hazards", []), Tune.f("cell"))
	var n := 0
	for tr: Dictionary in layout.get("traps", []):
		var trap := Trap.new()
		trap.world = self
		trap.kind = String(tr.kind)
		trap.width = float(tr.w)
		trap.offset = n * 0.7
		trap.position = Vector2(float(tr.x), float(tr.y))
		add_child(trap)
		n += 1

## Height of the floor under `p`: the level's floor in graph mode, else ground_y.
## Static so shots, parts and the Flare can ask without a level (tests: w null).
static func floor_at(w: World, p: Vector2) -> float:
	if w and w.level_room:
		return w.level_room.floor_below(p)
	return Tune.f("ground_y")

## True when a shot at `p` hits the ground (single room: below ground_y + `below`)
## or a solid cell of the level.
static func shot_blocked(w: World, p: Vector2, below: float) -> bool:
	if w and w.level_room:
		return w.level_room.solid(w.level_room.cell_of(p)) or p.y > w.level_room.rows * w.level_room.cell
	return p.y > Tune.f("ground_y") + below

## Builds the whole level of a location (graph mode, GDD level-structure §3.9):
## the LevelRoom, its packs on E markers (EnemyRoster rules, room number k from
## the level section), flyers on F, Болотница on B, the knight on K, chests,
## breakable walls, thorns; the hero on P; the camera on both axes inside the level.
func start_level(level: Dictionary, rng: RandomNumberGenerator) -> void:
	_clear_room()
	var loc: Dictionary = RunRoute.row(tier)
	var lr := LevelRoom.new()
	lr.look = loc.get("look", {})
	var vis := visuals_for({}, lr.look, loc)
	lr.vis = vis
	time_of_day = String(vis.get("time", TimeOfDay.DEFAULT))
	surface = true
	RenderingServer.set_default_clear_color(clear_color(vis, lr.look))
	room = lr
	level_room = lr
	add_child(lr)
	lr.build_level(level)
	var art := ArtSlice.new()
	art.room = lr
	add_child(art)
	lr.add_child(SupportLinks.new())  # У-3: support threads to buffed neighbours
	var table := Tune.table("enemies")
	var ros := EnemyRoster.for_tier(tier, Tune.table("locations"), Tune.data)
	var intro: Dictionary = ros.intro
	var lv: Dictionary = Tune.data.get("level", {})
	var gap := float(lv.get("member_gap", 70.0))
	var room_pack := {}
	var bogs_by_room := {}
	for m: Dictionary in level.marks:
		if String(m.ch) == "B":
			if not bogs_by_room.has(int(m.room)):
				bogs_by_room[int(m.room)] = []
			(bogs_by_room[int(m.room)] as Array).append(m.c)
	_threat_left.clear()
	var thorns_by_room := {}
	for r: Rect2 in lr.merged_rects("^"):
		var tri := lr.room_at(r.get_center())
		thorns_by_room[tri] = (thorns_by_room.get(tri, []) as Array) + ["thorns"]
	# У-2: rooms holding an encounter get its waves instead of their packs.
	var enc_rooms := {}
	for en: Dictionary in level.get("encounters", []):
		enc_rooms[int(en.room)] = true
		var site := EncounterSite.new()
		lr.add_child(site)
		site.setup(self, lr, en, rng.randi())
	# У-3: authored pack recipes first (front / back / high formation), role quotas as the fallback.
	var recipes: Array = Tune.table(PackRecipes.TABLE).get("recipes", [])
	var rcfg := PackRecipes.config(Tune.data)
	var wander := _wander_ctx(rng.seed)  # law 18 (own rng: the room stream is untouched)
	for i in (level.packs as Array).size():
		var pk: Dictionary = level.packs[i]
		if enc_rooms.has(int(pk.room)):
			continue
		var k := int(pk.k)
		var at := lr.cell_floor(pk.c)
		var sp := lr.span_at(at)
		var n := int(pk.size)
		var spot := String(pk.get("spot", ""))
		# LR-10: a lone mark is no formation: no recipe, its own kind below.
		var rec := PackRecipes.pick(rng, recipes, tier, k, n, intro, rcfg) if spot == "" else {}
		var kinds: Array[String] = []
		var lone_kind := spot_mob_kind(spot, intro, table, k, i) if not intro.is_empty() else ""
		if lone_kind != "":
			for j in n:
				kinds.append(lone_kind)
		elif not rec.is_empty():
			kinds.assign(rec.kinds)
		elif not intro.is_empty():
			kinds = EnemyRoster.pack_kinds_intro(rng, n, i, k, tier, intro, table, Tune.data, bogs_by_room.has(int(pk.room)))
		else:
			kinds = EnemyRoster.pack_kinds(rng, n, i, k, tier, ros.roster, ros.late, table, Tune.data)
		kinds.resize(_threat_cut(kinds, pk.elites, int(pk.room), tier, k, thorns_by_room.get(int(pk.room), [])))
		var away := -1 if String((level.rooms[int(pk.room)] as Dictionary).get("entry", "")).begins_with("R") else 1
		if kinds.is_empty():
			continue
		_wander_into(wander, kinds, pk.elites, int(pk.room))
		room_pack[int(pk.room)] = i
		for j in kinds.size():
			var e := EnemyRoster.make(kinds[j])
			if j in (pk.elites as Array):
				e.mark = EliteMarks.pick(rng, kinds[j], Tune.data)
				e.mark2 = NaviRunLaws.second_mark(rng, kinds[j], e.mark, Navi.level, Navi.table(), Tune.data)  # law 14
			var off := PackRecipes.slot_offset(rec.slots, j, away, gap, rcfg) if not rec.is_empty() else Vector2((j - (kinds.size() - 1) / 2.0) * gap, 0.0)
			var x := clampf(at.x + off.x, float(sp.x0) + 30.0, float(sp.x1) - 30.0)
			var y := at.y + off.y
			if bool(table[kinds[j]].get("flies", false)) and off.y == 0.0:
				y = at.y - rng.randf_range(140.0, 220.0)
			var en := spawn_enemy(e, Vector2(x, y), i, true, rng.randi())
			if spot == "A":
				en.ambush_hide()  # LR-11: hidden until the hero comes near (rise_warn tell)
	_first_nav(level, room_pack, lr, rng.randi())
	var npk := (level.packs as Array).size()
	# Flyers on F (only kinds already open at the room's k), Болотница on B.
	var fly_kinds: Array[String] = []
	for id: String in intro:
		if bool((table.get(id, {}) as Dictionary).get("flies", false)):
			fly_kinds.append(id)
	var bog_kind := EnemyRoster.spot_kind(intro, table, "bog")
	var rooms: Array = level.rooms
	var extra := 0
	for m: Dictionary in level.marks:
		var ri := int(m.room)
		var rr: Dictionary = rooms[ri]
		if String(rr.kind) in ["entry", "fork", "altar", "junction", "lairgate", "nook", "secret"] or enc_rooms.has(ri):
			continue
		var k := 1 if int(rr.sec) == 0 else int(rr.sec) + 1
		var pid := int(room_pack.get(ri, npk + 100 + ri))
		match String(m.ch):
			"F":
				var open: Array[String] = []
				for id in fly_kinds:
					if int(intro[id]) <= k:
						open.append(id)
				if not open.is_empty() and rng.randf() < float(lv.get("flyer_chance", 0.6)):
					spawn_enemy(EnemyRoster.make(open[rng.randi_range(0, open.size() - 1)]), lr.cell_floor(m.c) - Vector2(0, 20), pid, true, rng.randi())
			"B":
				if bog_kind != "" and int(intro[bog_kind]) <= k and extra < 60 and rng.randf() < float(lv.get("bog_chance", 0.5)):
					var b := EnemyRoster.make(bog_kind)
					b.set("in_bog", true)
					spawn_enemy(b, Vector2((m.c.x + 0.5) * lr.cell, m.c.y * lr.cell), pid, true, rng.randi())
					extra += 1
	var kn: Dictionary = level.get("knight", {})
	if not kn.is_empty():
		spawn_enemy(Knight.new(), lr.cell_floor(kn.c), npk + 50, true, rng.randi())
	# Loot-and-chests §3.6: at most one challenge chest a level (from the level seed).
	var meta0: MetaState = director.game.meta if director and director.game else null
	var chal := ChallengeChest.pick(level.chests, level.rooms, int(level.get("seed", 0)), tier, Navi.level,
		meta0 == null or meta0.runs <= 1, Tune.table("loot").get("challenge", {}))
	for ci in (level.chests as Array).size():
		var c: Dictionary = level.chests[ci]
		var ch: Chest = ChallengeChest.new() if ci == int(chal.i) else Chest.new()  # one node, no orphan
		if ch is ChallengeChest:
			(ch as ChallengeChest).kind = String(chal.kind)
		ch.world = self
		ch.rich = bool(c.rich)
		ch.grade_min = String(c.get("grade_min", ""))  # loot-and-chests §3.7
		ch.clear_room = int(c.room) if bool(c.get("clear", false)) and not ch is ChallengeChest else -1
		ch.vault = bool(c.get("vault", false))
		if ch.vault:
			ch.seal = String((level.rooms[int(c.room)] as Dictionary).get("seal", ""))
		ch.position = lr.cell_floor(c.c)
		for h: Node in lr.get_children():
			if h is IzbaHouse:
				ch.position = (h as IzbaHouse).clear_spot(ch.position, lr)
				if (h as IzbaHouse).is_inside(ch.position):
					ch.house = h as IzbaHouse  # inside the izba, not painted over its facade
		ch.position.y = Chest.floor_y(ch.position, lr)
		add_child(ch)
	for wl: Dictionary in level.walls:
		var bw := BreakableWall.new()
		var c0: Vector2i = wl.c0
		var c1: Vector2i = wl.c1
		bw.w = lr.cell
		bw.h = (c1.y - c0.y + 1) * lr.cell
		bw.world = self
		bw.position = Vector2((c0.x + 0.5) * lr.cell, (c1.y + 1) * lr.cell)
		for hn: Node in lr.get_children():
			if hn is IzbaHouse and (hn as IzbaHouse).has_facade() and BreakableWall.beside_house(c0, c1, (hn as IzbaHouse).house):
				bw.log_wall = true  # the izba's own side wall: logs, not a stone column over its edge
		bw.rng = RandomNumberGenerator.new()
		add_child(bw)
	var atbl := Tune.table("artifacts")
	var meta: MetaState = director.game.meta if director and director.game else null
	for sl: Dictionary in level.get("seals", []):
		var z: Vector2i = sl.z
		if z.x < 0:
			continue
		var se := Seal.new()
		se.world = self
		se.meta = meta
		se.tbl = atbl
		se.kind = String(sl.kind)
		se.cell = lr.cell
		se.position = lr.cell_floor(z)
		se.x_cells = sl.x
		se.w_cells = sl.wc
		var o: Vector2i = sl.o
		if o.x >= 0:
			se.hook = Vector2((o.x + 0.5) * lr.cell, (o.y + 0.5) * lr.cell)
			se.land = lr.cell_floor(lr.stand_near(o, int(sl.room)))
		add_child(se)
	if meta:
		_spawn_lore(level, lr, meta, rng.seed)
	var nt := 0
	for r: Rect2 in lr.merged_rects("^"):
		var trap := Trap.new()
		trap.world = self
		trap.kind = "thorns"
		trap.width = r.size.x
		trap.offset = nt * 0.7
		trap.position = Vector2(r.position.x, r.end.y)
		add_child(trap)
		nt += 1
	LateHazards.spawn(self, level, lr)  # LD-1 / LD-2: R, f, j, U, Y, Q, T, M
	_spawn_braziers(level, lr)
	var start := lr.cell_floor(Vector2i(2, 2))
	for m: Dictionary in level.marks:
		if String(m.ch) == "P":
			start = lr.cell_floor(m.c)
	_add_hero(loc, vis, start, Rect2i(0, 0, int(lr.cols * lr.cell), int(lr.rows * lr.cell)))
	LevelFeatures.attach(self, level, lr, rng.seed)  # У-8 приметы, У-13 мутаторы, У-10 секреты, А-10
	cam.reset_smoothing()
	_add_navi_run({})

## Law 18 «Кочевые» (navi-turns.md §3.4а): the wander context of a room build,
## {} below the law or on the save's first run: {pool, rng, left: room -> n,
## no: combat rooms seen, cfg}. Its rng is seeded from `room_seed` only, so the
## room stream draws the same values as below виток 18.
func _wander_ctx(room_seed: int) -> Dictionary:
	if Navi.level <= 0 or first_run or not NaviLateLaws.wander_on(Navi.level, Navi.table()):
		return {}
	var cfg := NaviLateLaws.wander_cfg(Navi.table())
	var pool := NaviLateLaws.wander_pool(tier, Tune.table("locations"), Tune.table("enemies"))
	if pool.is_empty():
		return {}
	return { "pool": pool, "rng": NaviLateLaws.wander_rng(room_seed), "left": {}, "no": 0, "cfg": cfg }

## Law 18: gives one member of a pack `kinds` of room `room` to a wanderer from
## the next land while the room still has wanderers due (per_room; the first
## combat room always, the next ones by weight_mult). Elites keep their place.
## Checks read `wanderers` (kind ids placed in this build).
func _wander_into(ctx: Dictionary, kinds: Array[String], elites: Array, room: int) -> void:
	if ctx.is_empty():
		return
	var cfg: Dictionary = ctx.cfg
	var left: Dictionary = ctx.left
	var r: RandomNumberGenerator = ctx.rng
	if not left.has(room):
		ctx.no = int(ctx.no) + 1
		var room_no := int(ctx.no) if level_room else room_k
		left[room] = int(cfg.get("per_room", 1)) if NaviLateLaws.room_gets(room_no, cfg, r.randf()) else 0
	if int(left[room]) <= 0:
		return
	var j := NaviLateLaws.wander_slot(kinds, elites)
	if j < 0:
		return
	var id := NaviLateLaws.wander_pick(ctx.pool, kinds.size(), Tune.table("enemies"), Tune.data, r)
	if id == "":
		return
	kinds[j] = id
	left[room] = int(left[room]) - 1
	wanderers.append(id)

## Law 18: the wanderer kinds placed by the last room / level build (checks).
var wanderers: Array[String] = []

## Витки Нави run laws (NaviRun: law 12 reinforcements, the boss-law omen post),
## only on a виток above 0.
func _add_navi_run(layout: Dictionary) -> void:
	if Navi.level <= 0:
		return
	navi_run = NaviRun.new()
	navi_run.world = self
	navi_run.layout = layout
	add_child(navi_run)

## БЛ-1: threat budget still free per room (room index; -1 = the chunk room).
var _threat_left: Dictionary = {}

## Cuts a pack to its room's threat budget (ThreatBudget, redesign plan БЛ-1):
## returns how many of `kinds` spawn. The room's first pack opens its budget
## (minus its traps' threat). Without a run (checks) no novice cut applies.
func _threat_cut(kinds: Array[String], elites: Array, room_key: int, l: int, k: int, traps: Array) -> int:
	var c := ThreatBudget.config()
	var first := not _threat_left.has(room_key)
	if first:
		var runs: int = director.game.meta.runs if director and director.game and director.game.meta else int(c.novice_runs)
		_threat_left[room_key] = ThreatBudget.after_traps(ThreatBudget.budget(l, k, runs, c), ThreatBudget.traps_threat(traps, c), c)
	var f := ThreatBudget.fit(kinds, elites, float(_threat_left[room_key]), first, Tune.table("enemies"), c)
	_threat_left[room_key] = float(_threat_left[room_key]) - float(f.spent)
	return int(f.n)

## Room kinds that get fires (overhaul plan У-15): the fighting rooms.
const BRAZIER_ROOMS: Array[String] = ["arena", "hall", "gauntlet"]

## Stands nav_light.braziers_per_room cold fires in each fighting room, on the
## floor nearest the room's middle; a Flare lights them (Brazier).
func _spawn_braziers(level: Dictionary, lr: LevelRoom) -> void:
	var n := int((Tune.data.get("nav_light", {}) as Dictionary).get("braziers_per_room", 1))
	if n <= 0:
		return
	for ri in (level.rooms as Array).size():
		var room_d: Dictionary = level.rooms[ri]
		if not BRAZIER_ROOMS.has(String(room_d.get("kind", ""))):
			continue
		var rc := lr.room_rect(ri)
		for k in n:
			var o := Vector2i(int((rc.position.x + rc.size.x * float(k + 1) / float(n + 1)) / lr.cell), int(rc.get_center().y / lr.cell))
			var c := lr.stand_near(o, ri)
			if c == o and lr.solid(c):
				continue
			var bz := Brazier.new()
			bz.world = self
			bz.position = lr.cell_floor(c)
			add_child(bz)

## Opens the rune offer of `god` (§3.4). `wide` = «Широкий выбор» (4 cards).
## `opts` go to RuneOffer.build_offer (duos_open, legend_open).
func open_rune_offer(god: String, wide: bool = false, opts: Dictionary = {}) -> RuneOfferScreen:
	var scr := RuneOfferScreen.new()
	scr.build = build
	scr.hero = player
	scr.god = god
	scr.ids = RuneOffer.build_offer(god, build, offer_rng, Tune.data,
		maxi(2, int(Tune.f("offer_wide_count") if wide else Tune.f("offer_count")) - int(Ash.add("offer_minus"))) + int(opts.get("extra", 0)), opts)  # Пепел «Скупой дар»
	# redesign-plan С-3: a rarity per card, by the location (opts.loc).
	scr.rarity = RuneRarity.roll_offer(scr.ids, build.slot_of, offer_rng, int(opts.get("loc", 1)), Tune.table("rune_rarity"))
	if int(opts.get("rar_bump", 0)) > 0:  # GD-05 «Тёмная тропа»: one rarity step up
		scr.rarity = RoutePaths.bump(scr.rarity, int(opts.rar_bump), Tune.table("rune_rarity"))
	show_screen(scr)
	return scr

## Puts a full-screen Control on its own CanvasLayer above the game; the layer
## goes away with the screen. `layer_index` orders screens (summary above offers).
func show_screen(scr: Control, layer_index: int = 20) -> void:
	var layer := CanvasLayer.new()
	layer.layer = layer_index
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	layer.add_child(scr)
	layer.add_to_group("modal_screens")
	add_child(layer)
	scr.tree_exited.connect(func() -> void:
		layer.remove_from_group("modal_screens")
		layer.queue_free()
		_sync_hud())
	_sync_hud()

## The HUD hides under a cutscene; under a modal screen it dims to
## UiState.MODAL_HUD_ALPHA and the world hints stop drawing (ux-designer ТЗ
## UX-8, one flag UiState.modal_open; review r2 D20 had hidden it outright).
func _sync_hud() -> void:
	if not is_inside_tree():
		return
	var modal := false
	for n in get_tree().get_nodes_in_group("modal_screens"):
		if is_instance_valid(n) and not n.is_queued_for_deletion():
			modal = true
	UiState.modal_open = modal
	get_tree().call_group(UiState.HINT_GROUP, "queue_redraw")
	if hud_layer == null or not is_instance_valid(hud_layer):
		return
	hud_layer.visible = not (is_instance_valid(scene_node) and scene_node.is_inside_tree())
	var layers: Array = [hud_layer]
	for n in get_tree().get_nodes_in_group("hud_extra"):
		if n is CanvasLayer:
			(n as CanvasLayer).visible = hud_layer.visible
			layers.append(n)
	var a := UiState.hud_alpha(modal)
	for l: CanvasLayer in layers:
		for c in l.get_children():
			if c is CanvasItem:
				(c as CanvasItem).modulate.a = a

## Adds an enemy to the room: injects world, tier and walls, seeds its random
## stream, and puts it to sleep in pack `pack_id` (-1 = no pack) if `sleeping`.
func spawn_enemy(e: Enemy, at: Vector2, pack_id: int, sleeping: bool, rng_seed: int) -> Enemy:
	e.world = self
	e.tier = tier
	e.room_w = float(room.layout.w) if room else 0.0
	e.pack = pack_id
	e.asleep = sleeping
	e.face = -1
	e.show_state = ai_debug
	e.rng = RandomNumberGenerator.new()
	e.rng.seed = rng_seed
	e.position = at
	if level_room:
		level_room.fit_enemy(e)
	add_child(e)
	_nav_twins(e, at, pack_id, sleeping, rng_seed)
	return e

## Keeps the spot `at` where the hero arrives (a door, a gate, a level start)
## clear of enemies (owner bug 2026-12-02: through a gate the hero stood inside
## the Водяной waiting on the trail's K mark): every living enemy closer than
## level.arrive_clear px, a boss or a Хозяин closer than arrive_clear_boss,
## steps away within its own room to the nearest spot that far, and is fitted
## to its new floor. Returns how many enemies moved.
func clear_arrival(at: Vector2) -> int:
	if not is_inside_tree():
		return 0  # a world built off the tree (checks) has no enemy group yet
	var lv: Dictionary = Tune.data.get("level", {})
	var moved := 0
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null or e.dead or e.prop or e.is_queued_for_deletion():
			continue
		var need := arrival_gap(e.boss, lv)
		if e.position.distance_to(at) >= need:
			continue
		if level_room:
			var ri := level_room.room_at(e.position)
			if ri < 0:
				continue
			var lift := maxf(level_room.floor_below(e.position) - e.position.y, 0.0) if e.flies else 0.0
			e.position = level_room.cell_floor(level_room.stand_away(at, ri, need, e.position)) - Vector2(0.0, lift)
			level_room.fit_enemy(e)
		else:
			var w := float(room.layout.w) if room else e.position.x + need
			e.position.x = arrival_x(e.position.x, at.x, need, 40.0, w - 40.0)
		e.vel = Vector2.ZERO
		moved += 1
	return moved

## The clear distance, px, the hero's arrival keeps from an enemy (`boss` for a
## boss or a Хозяин) by `lv` (tuning level.arrive_clear / arrive_clear_boss). Pure.
static func arrival_gap(boss: bool, lv: Dictionary) -> float:
	return float(lv.get("arrive_clear_boss", 520.0)) if boss else float(lv.get("arrive_clear", 240.0))

## The x an enemy at `x` steps to in a flat room [lo, hi] to stand `need` px
## from the hero's arrival `hx`: on its own side, the other side when its own
## has no room, the farther wall when neither has. Pure (tested).
static func arrival_x(x: float, hx: float, need: float, lo: float, hi: float) -> float:
	var side := 1.0 if x >= hx else -1.0
	var mine := hx + side * need
	if mine >= lo and mine <= hi:
		return mine
	var other := hx - side * need
	if other >= lo and other <= hi:
		return other
	return hi if hi - hx >= hx - lo else lo

## LR-10: the kind of a lone mark among the kinds open at room `k` (`intro`:
## kind -> first k): an archer nest N takes a ranged walker, an ambush A an
## ambusher (else any walker); a lone e and a mini-scene m take the pack's
## kinds (""). `pick` chooses among the kinds that fit (pack index). Pure.
static func spot_mob_kind(spot: String, intro: Dictionary, table: Dictionary, k: int, pick: int = 0) -> String:
	var want := ""
	match spot:
		"N":
			want = "ranged"
		"A":
			want = "ambusher"
		_:
			return ""
	var ids: Array = intro.keys()
	ids.sort()
	var fit: Array = []
	for id: String in ids:
		var row: Dictionary = table.get(id, {})
		if int(intro[id]) <= k and not bool(row.get("flies", false)) and String(row.get("pack_role", "")) == want \
				and String(row.get("spot", "")) == "":
			fit.append(id)
	# re-review 2026-11-30: not always the first by name; `pick` (the pack
	# index) spreads the nests and ambushes of a level over every kind that fits.
	return "" if fit.is_empty() else String(fit[posmod(pick, fit.size())])

## CD-4 «Первый забег показывает правило»: the first run's room_n-th fight room
## (encounters.json first_nav) gets one scripted Навий beside its pack. Pure pick
## in first_nav_room(); the enemy is marked `first_nav` (Enemy.is_nav).
func _first_nav(level: Dictionary, room_pack: Dictionary, lr: LevelRoom, seed_v: int) -> void:
	var cfg: Dictionary = Tune.table("encounters").get("first_nav", {})
	if not first_run or cfg.is_empty() or tier != int(cfg.get("tier", 1)):
		return
	var ri := first_nav_room(room_pack, int(cfg.get("room_n", 3)))
	if ri < 0:
		return
	var pi := int(room_pack[ri])
	var pk: Dictionary = (level.packs as Array)[pi]
	var e := EnemyRoster.make(String(cfg.get("kind", "crawler")))
	if e == null:
		return
	e.set_meta(&"first_nav", true)
	var at := lr.cell_floor(pk.c)
	var sp := lr.span_at(at)
	spawn_enemy(e, Vector2(clampf(at.x + float(cfg.get("dx", 140.0)), float(sp.x0) + 30.0, float(sp.x1) - 30.0), at.y), pi, true, seed_v)
	e.max_hp *= float(cfg.get("hp_mult", 0.5))
	e.hp = e.max_hp

## Room index of the `n`-th fight room (rooms holding a pack, in level order); -1 = too few. Pure.
static func first_nav_room(room_pack: Dictionary, n: int) -> int:
	var rooms: Array = room_pack.keys()
	rooms.sort()
	return int(rooms[n - 1]) if n >= 1 and rooms.size() >= n else -1

## «Купальская ночь» (С-9 / СВ-6): a Навий gets nav_mult - 1 twins beside it.
func _nav_twins(e: Enemy, at: Vector2, pack_id: int, sleeping: bool, rng_seed: int) -> void:
	var n := CrossroadsRules.nav_twins({ "nav_mult": nav_mult })
	if n <= 0 or e.boss or e.has_meta(&"nav_twin") or first_run or not bool(e.stats.get("nav", false)):
		return
	for i in n:
		var t := EnemyRoster.make(e.skin_id if e.skin_id != "" else e.kind_id)
		if t == null:
			return
		t.set_meta(&"nav_twin", true)
		spawn_enemy(t, at + Vector2(70.0 * (i + 1) * (1 if i % 2 == 0 else -1), -4.0), pack_id, sleeping, rng_seed + 7919 * (i + 1))

## Wakes every sleeping enemy of one pack (room-generation §3.5: only that pack).
func wake_pack(pack_id: int) -> void:
	Enemy.wake_pack(get_tree().get_nodes_in_group("enemies"), pack_id)

## Freezes the action for `t` seconds. A running hitstop is extended to the
## larger of the two, never summed (GDD movement-and-combat §3.10, F13).
func request_hitstop(t: float) -> void:
	hitstop = maxf(hitstop, t * GameSettings.hitstop_k)  # «Стоп-кадр при ударе» (Настройки)

## Shakes the screen with strength `s` px; the stronger shake wins.
func add_shake(s: float) -> void:
	if GameSettings.shake_on:  # «Меньше движения» (И-10) weakens it
		shake = maxf(shake, s * GameSettings.shake_mult(GameSettings.reduce_motion_on, GameSettings.access_table()))

## Slows the world to `scale` for `t` real seconds (Flare breath). The stronger
## (smaller) slow and the longer time win; never summed.
func request_slow(scale: float, t: float) -> void:
	slow = minf(slow, scale) if slow_t > 0.0 else scale
	slow_t = maxf(slow_t, t)

## Multiplier for actors' dt: `slow` while a slow runs, else 1.
func time_mult() -> float:
	return slow if slow_t > 0.0 else 1.0

## Sets the open-sky flag of the room the hero is in (LevelFlow).
func set_surface(on: bool) -> void:
	surface = on

## Flashes the screen (PostFx white flash, F5 `flash`); the stronger wins.
func add_flash(v: float) -> void:
	var m := GameSettings.flash_k  # «Яркость вспышек» (Настройки), flash_off_mult..1
	flash = clampf(maxf(flash, v * m), 0.0, 1.0)

## Adds a shock ring (down-strike slam) at a point.
func add_ring(at: Vector2, r: float) -> void:
	rings.append({ "p": at, "r": r, "t": 0.0 })

## True while something else drives cam.zoom (a boss finisher): the boss-fight
## ease in _process leaves the zoom alone.
var cam_zoom_hold: bool = false
## Seconds until the next scan for an awake boss (the scan is not per frame).
var _boss_scan_t: float = 0.0
## Last scan: an awake, living boss is in the room.
var _boss_near: bool = false

## Extra camera zoom over the art scale camera_zoom (tuning camera_view_zoom, 1 when absent).
static func view_zoom() -> float:
	return Tune.f("camera_view_zoom") if Tune.data.has("camera_view_zoom") else 1.0

## View zoom the camera eases toward: camera_boss_view_zoom while a boss fight
## is on (owner 2026-12-01: «камеру чуть дальше во время босс файтов»), else
## camera_view_zoom. Pure.
static func target_view_zoom(boss_fight: bool) -> float:
	if boss_fight and Tune.data.has("camera_boss_view_zoom"):
		return Tune.f("camera_boss_view_zoom")
	return view_zoom()

## True when `enemies` holds an awake, living boss.
static func boss_awake(enemies: Array) -> bool:
	for n in enemies:
		var e := n as Enemy
		if e and e.boss and not e.dead and not e.asleep:
			return true
	return false

## Eases cam.zoom toward the boss-fight or the normal view (see target_view_zoom).
func _ease_boss_zoom(dt: float) -> void:
	if cam_zoom_hold:
		return
	_boss_scan_t -= dt
	if _boss_scan_t <= 0.0:
		_boss_scan_t = 0.25
		_boss_near = boss_awake(get_tree().get_nodes_in_group("enemies"))
	var want := Tune.f("camera_zoom") * target_view_zoom(_boss_near)
	var rate := Tune.f("camera_zoom_rate") if Tune.data.has("camera_zoom_rate") else 1.6
	var z := move_toward(cam.zoom.x, want, rate * dt * absf(want - cam.zoom.x) + 0.02 * dt)
	cam.zoom = Vector2(z, z)

## Camera follow at the render rate, after the hero's physics step
## (CameraFollow: dead zone, look-ahead, fall lead, room bounds, frame guard).
func _process(dt: float) -> void:
	if cam and cam_follow and player and is_instance_valid(player) and cam.get_parent() == player:
		_ease_boss_zoom(dt)
		var view := get_viewport_rect().size / cam.zoom
		cam.global_position = cam_follow.step(player.global_position, player.velocity, player.face, view, dt)

func _physics_process(dt: float) -> void:
	_sync_hud()
	hitstop = maxf(0.0, hitstop - dt)
	slow_t = maxf(0.0, slow_t - dt)
	if slow_t <= 0.0:
		slow = 1.0
	flash = maxf(0.0, flash - dt * Tune.f("flash_decay"))
	shake = maxf(0.0, shake - dt * Tune.f("shake_decay"))
	if cam:
		# Shake moves the offset, never the zoom (ADR-0004).
		cam.offset = CAM_OFFSET + Vector2(randf_range(-shake, shake), randf_range(-shake, shake))
	for r: Dictionary in rings:
		r.t += dt
	var ring_time := Tune.f("ring_time")
	rings.assign(rings.filter(func(r: Dictionary) -> bool: return r.t < ring_time))
	if hud and player and director:
		hud.text = Loc.t(director.hud_text())
	elif hud and player:
		var awake := 0
		var total := 0
		for e in get_tree().get_nodes_in_group("enemies"):
			total += 1
			if not (e as Enemy).asleep:
				awake += 1
		hud.text = Loc.t("Навь — проверка основы (Godot)    Комната %d, ширина %d px    Враги: %d (не спят %d)    HP %d  Щит %d\n%s\nA/D бег · Пробел прыжок · J удар (W вверх, S в воздухе вниз) · Shift перекат/рывок · L Вспышка · U доп. оружие · E взять" % [room_k, int(room.layout.w), total, awake, roundi(player.hp), roundi(player.shield), build.hud_text()])
	queue_redraw()

func _draw() -> void:
	for r: Dictionary in rings:
		var k: float = r.t / Tune.f("ring_time")
		PaintFx.arc(self, r.p, r.r * k, PI, TAU, 32, Color(0.85, 0.75, 0.5, 1.0 - k), 6.0)
