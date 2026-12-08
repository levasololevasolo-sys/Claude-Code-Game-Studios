## The hero: run, variable jump, coyote time, jump buffer, ground roll / air dash,
## a three-swing blade combo, an up strike, and a down strike that pogos off foes
## and slams the ground. The origin sits at the feet. Ported from updatePlayer().
## Weapons (GDD weapons-and-loot §3.2-3.6): the combo, hit window, reach, lunge
## and charge come from the main Weapon's strike body (weapon_bodies.json) and
## row (weapons.json); its `mech` adds one mechanic (_mech_mult, _mech_on_hit,
## kill / hurt hooks). The secondary weapon fires on the `sub` action with its
## own cooldown (SubWeapons); its hits carry the Strike-slot god's status at
## sub_god_k (sub_hit). Without an injected weapon the hero holds Меч-кладенец ★
## (legacy checks keep the blade numbers of the port).
## Wears an Amulet (GDD amulet-and-flare): landed hits charge it, a health hit in
## overcharge spills it, the `flare` action starts the 0.12 s breath (world slow,
## hero frozen and invulnerable) and then releases a Flare of the amulet's shape.
class_name Player
extends CharacterBody2D

## Emitted when a strike connects with an enemy; dmg is what the enemy took.
signal hit_landed(enemy: Enemy, dmg: float)
## Emitted when the hero loses hp (shield-absorbed damage excluded).
signal hurt_taken(amount: float, hit: Hit)
## Emitted once when hp reaches 0.
signal died(hit: Hit)
## Emitted when a Нить Мокоши token kept the hero up (GDD difficulty §3.5).
signal revived
## Emitted when the breath ends, just before the new Flare enters the world (an
## instant shape strikes in its _ready, so listeners connect to `struck` here).
signal flare_released(flare: Flare)
## Emitted when a weapon slot changes ("arm" or "sub").
signal weapon_changed(slot: String)
## Emitted when a secondary-weapon hit lands; dmg is what the enemy took.
signal sub_landed(enemy: Enemy, dmg: float)
## Emitted at the end of every physics tick, hitstop ticks included. Test drivers
## await it so the input they set is guaranteed to have been read.
signal stepped
## Parry (GDD parry): the window opened / a melee blow was caught (`result` of
## Enemy.parried: "arm", "nick", "stun") / the window ran out empty. The hero
## visual hooks its parry pose here (or uses parrying() / parry_pose()).
signal parry_started
signal parry_succeeded(enemy: Enemy, result: String)
signal parry_whiffed

const W: float = 28.0
const H: float = 64.0
const PLATFORM_LAYER: int = 2

## The combat scene root: hit feel goes through request_hitstop(), add_shake(),
## add_ring(). Null in isolated tests.
var world: World
var hp: float = 100.0
## Shield points (from Zhiva); absorbs damage before hp (GDD §3.11).
var shield: float = 0.0
var dead: bool = false
## Нить Мокоши tokens left (GDD difficulty F5); set by RunDirector, 0 in checks.
var revives: int = 0
## Share of max hp each remaining revive token stands up with, front first
## (Legacy.revive_plan: Крепкая нить, Вторая нить, then Нить Мокоши). A token
## past its end uses difficulty revive_hp_frac.
var revive_fracs: Array[float] = []
var face: int = 1
var coyote_t: float = 0.0
## Jumps left in the air (fix-plan P1-15 double jump); refilled on landing.
var air_jumps_left: int = 0
var jump_buf: float = 0.0
var atk_buf: float = 0.0
## Dash pressed while it could not start (cooldown, a dash running): it starts
## as soon as it can within dash_buffer s (review P1-1).
var dash_buf: float = 0.0
var drop_t: float = 0.0
var dash_t: float = 0.0
var dash_dur: float = 0.0
var dash_cd: float = 0.0
var dash_dir: int = 1
var rolling: bool = false
## Шишиги hanging on the hero now (bestiary §3.2, B7); each slows the run.
var cling_n: int = 0
## Витки law 16 (NaviHazards): run speed and jump height multipliers of the
## Навье пятно the hero stands in; 1.0 = none (виток 0 never sets them).
var navi_slow: float = 1.0
var navi_jump: float = 1.0
## Снежница frost (bestiary §3.4, B5): marks on the hero, decay clock, freeze
## left (no walking, striking, dashing or parrying, edge case 7), freeze guard left.
var frost: int = 0
var frost_clock: float = 0.0
var frozen_t: float = 0.0
var freeze_guard_t: float = 0.0
## Share of frost marks owed under «Последний сноп» (TrophyRules passive "cold").
var _frost_share: float = 0.0
var inv: float = 0.0
var atk_t: float = 0.0
var atk_dur: float = 0.0
var atk_dir: String = "side"
var combo: int = 0
var combo_t: float = 0.0
var slammed: bool = false
var hit_set: Array[Enemy] = []
## Parry (GDD parry): window left, cooldown, whiff lock, spark time, catches so far.
var parry_t: float = 0.0
var parry_cd: float = 0.0
var parry_lock: float = 0.0
var parry_fx: float = 0.0
var parry_count: int = 0
var _tap_parry: bool = false
var run_ph: float = 0.0
var land: float = 0.0
var ghosts: Array[Dictionary] = []
var was_on_floor: bool = false
var fall_v: float = 0.0
## The worn amulet (injected by World; a ring amulet is made if left null).
var amulet: Amulet
## The hero's runes (gods-and-runes). Injected by World; empty if left null.
var build: RunBuild
## Enemies the current dash already passed through (each once per dash).
var dash_set: Array[Enemy] = []
## Element of the Flare, set from build.flare_element() at each press. HOOK: set from the god of the Flare-slot rune when
## gods-and-runes is ported (FlareElement documents the ids); "pure" = no rune.
var flare_element: String = FlareElement.PURE
## Seconds of the breath left (frozen, invulnerable, world slowed); 0 = none.
var flare_t: float = 0.0
## Power P captured at the press (F3).
var flare_p: float = 0.0
## Echoes of released Flares waiting their gap (Эхо Вспышки, RodRunes.echo_schedule).
var flare_echoes: Array[Dictionary] = []
## Buffered Flare press (during a dash), s.
var flare_buf: float = 0.0
## Scripted input for automated runs. Set `scripted` to true and fill `fake` with
## action -> bool to drive the hero instead of the real Input.
var scripted: bool = false
var fake: Dictionary = {}
var _fake_prev: Dictionary = {}
var _tap_jump: bool = false
var _tap_strike: bool = false
var _tap_dash: bool = false
var _tap_flare: bool = false
var _tap_sub: bool = false
## Two hands (overhaul plan Б-2): the second main weapon and the swap cooldown.
var hands: HandSwap
var _tap_swap: bool = false
## Main weapon (weapons-and-loot §3.3). Injected by World; Меч-кладенец ★ if null.
var weapon: Weapon
## Secondary weapon (§3.4); null = empty slot (a new save has none).
var sub: Weapon
## Seconds until the secondary weapon can fire again; buffered press.
var sub_cd: float = 0.0
var sub_buf: float = 0.0
## «Двойное»: seconds until the second fire (< 0 = none pending).
var sub_twice_t: float = -1.0
## Aim (§3.4 «Прицел», AimRules): `aim` held this tick; unit direction of the
## next aimed shot; the last input came from a gamepad (then the right stick
## aims). Scripted runs set fake["aim"] and `fake_aim_point` (world px).
var aiming: bool = false
var aim_dir: Vector2 = Vector2.RIGHT
var aim_pad: bool = false
var fake_aim_point: Vector2 = Vector2.ZERO
## Ярый меч: current damage bonus (0 .. cap).
var rage: float = 0.0
## Seconds since the last dash ended (Сулица-стрела); 0 while dashing.
var since_dash: float = 99.0
## Rolls of affix chances (seeded by World).
var roll_rng: RandomNumberGenerator = RandomNumberGenerator.new()
## Seconds left of the hand swap animation (the weapons trade places between
## the fist and the back), and its length (tuning hand_swap.anim).
var swap_t: float = 0.0
var swap_dur: float = 0.22
var _quaked: bool = false
var _blasts: int = 0
## The cutout rig (ADR-0005, HeroVisual); null if the scene is missing. Reads
## this node's state only; when present, _draw() keeps just the shield ring.
var visual: Node2D
## God helpers in the world (gods-expansion): disks, dog, suns, cross, forge shots.
var powers: GodPowers
## Горн Сварога charged strike (gods-expansion §3.12): charging, seconds held,
## and true while the charged strike itself plays.
var charging: bool = false
var charge_t: float = 0.0
var charged_now: bool = false
var _fin_hits_left: int = 0
var _fin_hits_t: float = 0.0
var _fin_hits_gap: float = 0.15
## Own moveset (GD-04): seconds left of a spin (fin / hold `spin`), its damage
## × per tick, its move speed ×, and the pull at its end.
var spin_t: float = 0.0
## Seconds left of the throw pose after a sub-weapon shot, and its length
## (tuning throw_anim_time); read by HeroVisual.choose() for the throw sheet.
var throw_t: float = 0.0
var throw_dur: float = 0.25
## A scripted whole-body pose (a boss finisher's fin_raise / fin_thrust) and its
## progress 0..1; "" = none. Shown only by a visual that has the sheet.
var pose_anim: String = ""
var pose_k: float = 0.0
var _spin_k: float = 0.0
var _spin_move: float = 1.0
var _spin_pull: bool = false
## Knockback of a spin tick as × knockback (the spin row's kb; not the finisher's).
var _spin_kb: float = 1.0
## Own moveset: the finisher mover (dash_slash / reap) seconds left and px/s,
## where the dash started (its sweep is hit), and the reap's front half.
var _mv_t: float = 0.0
var _mv_v: float = 0.0
var _mv_from: float = NAN
var _reap: bool = false
var _reap_front: bool = false
## The reap's step back (px) still to play once its front cut is over (GD-04).
var _reap_step: float = 0.0
var _dash_paid: bool = false
const VISUAL_SCENE: String = "res://scenes/hero/hero_visual.tscn"
## Pre-rendered 3D-to-2D hero (art slice); chosen by visual_scene_path().
## Drawn weapon sprites (tools/asset-pipeline/enemies2d/weapons.py).
const WEAPON_ART: String = "res://assets/art/sprites/weapons_drawn/"
static var _weapon_art: Dictionary = {}
static var _weapon_tex: Dictionary = {}
const SPRITE_SCENE: String = "res://scenes/hero/hero_sprite.tscn"
## Hand-drawn hero «Медвежья шкура» (tools/asset-pipeline/hero2d); the default.
const DRAWN_SCENE: String = "res://scenes/hero/hero_drawn.tscn"

## Check modes that inspect the cutout rig itself (HeroVisual tiers, rig poses):
## they get the rig unless `--hero-art=` is given explicitly. The base check shows
## the hero the game shows (bot QA 2026-11-28: the old rig read as a tiny hero).
const RIG_MODES: Array[String] = ["--hero-shots="]

## The hero visual scene: the project setting navi/art/hero_art ("drawn" =
## hand-drawn hero sheets, the default; "sprite" = pre-rendered 3D hero; "rig" =
## cutout rig), forced to the rig in RIG_MODES; `-- --hero-art=drawn|sprite|rig`
## overrides both.
static func visual_scene_path(args: PackedStringArray) -> String:
	var art := String(ProjectSettings.get_setting("navi/art/hero_art", "rig"))
	for a in args:
		for m in RIG_MODES:
			if a.begins_with(m):
				art = "rig"
	for a in args:
		if a.begins_with("--hero-art="):
			art = a.trim_prefix("--hero-art=")
	if art == "drawn" and ResourceLoader.exists(DRAWN_SCENE):
		return DRAWN_SCENE
	return SPRITE_SCENE if art == "sprite" and ResourceLoader.exists(SPRITE_SCENE) else VISUAL_SCENE

func _ready() -> void:
	hp = Legacy.max_hp()
	collision_mask = 1 | PLATFORM_LAYER
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(W, H)
	shape.shape = rect
	shape.position = Vector2(0, -H / 2.0)
	add_child(shape)
	floor_snap_length = Tune.f("floor_snap")
	# Smooth ground (owner 2026-11-30): ramps up to 45 deg are floor, walked at
	# the same speed as flat ground and held to on the way down.
	floor_max_angle = deg_to_rad(Tune.f("floor_max_deg")) if Tune.data.has("floor_max_deg") else floor_max_angle
	floor_constant_speed = true
	if amulet == null:
		amulet = Amulet.make("ring", Tune.data)
	if build == null:
		build = RunBuild.make()
	if weapon == null:
		weapon = Weapon.make("blade")
	if hands == null:
		hands = HandSwap.make(Tune.data)
	Events.enemy_killed.connect(_on_enemy_killed)
	Events.break_finished.connect(_on_break_finished)
	powers = GodPowers.new()
	powers.hero = self
	add_child(powers)
	# Input before damage in one tick (amulet-and-flare §5): the hero's tick runs
	# before the enemies', the World's (hitstop/slow clocks) before the hero's.
	process_physics_priority = -1
	var vis_path := visual_scene_path(OS.get_cmdline_user_args())
	if ResourceLoader.exists(vis_path):
		visual = (load(vis_path) as PackedScene).instantiate() as Node2D
		visual.set("player", self)
		add_child(visual)
		if visual.has_method("set_weapon_sprite"):
			visual.call("set_weapon_sprite", null)
		# The weapon is drawn by this node (_draw_blade): the hero sprite goes
		# under it, or the club hid behind the body (developer report 2026-11-28).
		if not visual.get("bakes_weapon"):
			visual.show_behind_parent = true
		# the near fist over the weapon grip (HeroSprite, report 2026-11-28)
		var fist: Node = visual.call("make_fist") if visual.has_method("make_fist") else null
		if fist:
			add_child(fist)
		# the second weapon of a pair in the far fist of the redrawn sheets:
		# always behind the body (the far arm is), drawn first among the children
		_far_node = Node2D.new()
		_far_node.name = "FarWeapon"
		_far_node.show_behind_parent = true
		_far_node.draw.connect(_draw_far_weapon)
		add_child(_far_node)
		move_child(_far_node, 0)
	var smear := WeaponSmear.new()
	smear.hero = self
	add_child(smear)
	var reticle := AimReticle.new()
	reticle.hero = self
	add_child(reticle)

func _held(a: StringName) -> bool:
	return bool(fake.get(a, false)) if scripted else Input.is_action_pressed(a)

func _tapped(a: StringName) -> bool:
	if scripted:
		return bool(fake.get(a, false)) and not bool(_fake_prev.get(a, false))
	return Input.is_action_just_pressed(a)

func _physics_process(dt: float) -> void:
	# Read taps before the hitstop freeze: just_pressed lasts one tick and would be lost.
	if _tapped(&"jump"):
		_tap_jump = true
	if _tapped(&"strike"):
		_tap_strike = true
	if _tapped(&"dash"):
		_tap_dash = true
	if _tapped(&"flare"):
		_tap_flare = true
	if _tapped(&"sub") and UnlockFlow.open("sub"):  # И-2 onboarding gate
		_tap_sub = true
	if _tapped(&"swap"):
		_tap_swap = true
	if _tapped(&"parry") and UnlockFlow.open("parry"):  # И-2 onboarding gate
		_tap_parry = true
	if world and world.hitstop > 0.0:
		_end_tick()
		return
	_step(dt)
	_end_tick()

func _end_tick() -> void:
	_fake_prev = fake.duplicate()
	stepped.emit()

func _step(dt: float) -> void:
	var mx: int = (1 if _held(&"move_right") else 0) - (1 if _held(&"move_left") else 0)
	if _tap_jump:
		jump_buf = Tune.f("jump_buffer")
	if _tap_strike:
		atk_buf = Tune.f("strike_buffer")
	if _tap_dash:
		dash_buf = Tune.f("dash_buffer")
	var want_dash: bool = dash_buf > 0.0
	if _tap_flare:
		flare_buf = Tune.f("flare_buffer")
	_tap_jump = false
	_tap_strike = false
	_tap_dash = false
	_tap_flare = false
	if _tap_sub:
		sub_buf = Tune.f("sub_buffer")
	_tap_sub = false
	_tick_frost(dt)
	if frozen_t > 0.0:
		# Frozen (bestiary §3.4, edge case 7): no input at all, running dash i-frames stay.
		mx = 0
		want_dash = false
		_tap_parry = false
		atk_buf = 0.0
		sub_buf = 0.0
		_tap_swap = false
		jump_buf = 0.0
		velocity.x = 0.0
	_update_parry(dt)
	if parry_lock > 0.0:
		# A whiffed parry leaves the hero open: no strike, dash or parry (GDD parry §3.2).
		atk_buf = 0.0
		want_dash = false
		dash_buf = 0.0
	_blasts = 0
	if flare_t > 0.0:
		_breath(dt)
		return
	if flare_buf > 0.0 and dash_t <= 0.0:
		flare_buf = 0.0
		if _press_flare():
			_breath(0.0)
			return
	flare_buf -= dt
	dash_buf -= dt  # after the Flare's breath: a dash pressed during it waits (P1-1)
	var on_floor := is_on_floor()
	if want_dash and dash_cd <= 0.0 and dash_t <= 0.0:
		dash_buf = 0.0
		rolling = on_floor
		dash_dur = Tune.f("roll_time") if rolling else Tune.f("dash_time")
		dash_t = dash_dur
		dash_cd = build.dash_cd(Tune.data, dash_dur, Legacy.add("dash_cd")) * (amulet.mod("dash_cd_mult") if amulet else 1.0)  # legs: armor (balance pass 3)  # Перекрёсток (С-9)
		if build.slot_god("dash") == "yarilo" and hp < Legacy.max_hp() * build.slot_value("dash", "low", 0.35):
			dash_cd = maxf(Tune.f("dash_cd_floor"), dash_cd * build.slot_value("dash", "low_cd", 1.0))
		dash_set.clear()
		_dash_paid = false
		charging = false
		if build.slot_god("dash") == "khors" and powers:
			powers.add_orbit(int(build.slot_value("dash", "orbit_add", 1.0)), build.slot_value("dash", "orbit_time", 4.0))
		dash_dir = mx if mx != 0 else face
		face = dash_dir
		inv = maxf(inv, dash_dur + 0.05 + build.value(build.slots.dash, "inv_bonus", 0.0))
		Events.hero_acted.emit(&"roll" if rolling else &"dash", 1.0)
		atk_t = 0.0
		if amulet.dash_charge() > 0.0:
			amulet.add_flat(amulet.dash_charge())
	if dash_t > 0.0:
		dash_t -= dt
		if rolling:
			velocity.x = dash_dir * Tune.f("dash_speed") * Tune.f("dash_time") / Tune.f("roll_time") * Tune.f("roll_speed_mult")
			velocity.y = minf(velocity.y + Tune.f("gravity") * dt, Tune.f("max_fall"))
		else:
			velocity.x = dash_dir * Tune.f("dash_speed")
			velocity.y = 0.0
			var gi := Tune.f("ghost_interval")
			if int(dash_t / gi) != int((dash_t + dt) / gi):
				ghosts.append({ "p": position, "t": Tune.f("ghost_life"), "face": face })
		_dash_hits()
		since_dash = 0.0
		if dash_t <= 0.0:
			velocity.x = dash_dir * Tune.f("run_speed")
			_dash_end()
	else:
		var slow := Tune.f("attack_move_slow") if atk_t > 0.0 or charging else 1.0
		if aiming and sub != null and AimRules.aimable(sub.row()):
			slow *= Tune.f("aim_move_mult")
		slow *= SwampRules.cling_slow_mult(cling_n, Tune.f("cling_slow"), int(Tune.f("cling_max")))
		# Bog water `~` of a level (level-structure §3.2): slower, lower jump.
		var bog := world != null and world.room is LevelRoom and (world.room as LevelRoom).in_bog(position)
		if bog:
			var bog_k := float((Tune.data.get("level", {}) as Dictionary).get("bog_speed_mult", 0.6))
			slow *= float(TrophyRules.passive(world, "water").get("slow", bog_k))  # Ключ-родник (БС-1)
		slow *= navi_slow  # law 16: a Навье пятно
		slow *= _spin_move if spin_t > 0.0 else 1.0  # GD-04 spin: the hero walks slower
		var target := mx * Tune.f("run_speed") * slow * build.value("stribog_p", "run", 1.0)
		velocity.x += (target - velocity.x) * minf(1.0, dt * (Tune.f("accel_ground") if on_floor else Tune.f("accel_air")))
		if mx != 0 and atk_t <= 0.0:
			face = mx
		var g := Tune.f("gravity")
		if not _held(&"jump") and velocity.y < 0.0:
			g *= Tune.f("jump_cut_gravity")
		velocity.y = minf(velocity.y + g * dt, Tune.f("max_fall"))
		if jump_buf > 0.0:
			if _held(&"move_down") and on_floor and _on_platform():
				drop_t = Tune.f("drop_time")
				jump_buf = 0.0
			elif on_floor or coyote_t > 0.0:
				velocity.y = -Tune.f("jump_speed") * (NaviLateLaws.jump_speed_mult(navi_jump) if navi_jump != 1.0 else 1.0)
				if bog:
					var lv: Dictionary = Tune.data.get("level", {})
					velocity.y = -minf(Tune.f("jump_speed"), sqrt(2.0 * Tune.f("gravity") * float(lv.get("bog_jump_cells", 2)) * Tune.f("cell") + 1.0))
				coyote_t = 0.0
				jump_buf = 0.0
				Events.hero_acted.emit(&"jump", 1.0)
			elif air_jumps_left > 0 and not bog:
				# double jump (fix-plan P1-15): a slightly lower second jump
				velocity.y = -Tune.f("jump_speed") * Tune.f("air_jump_mult")
				air_jumps_left -= 1
				jump_buf = 0.0
				Events.hero_acted.emit(&"jump", 0.8)
				if RodRunes.feathers_on(build):
					_moth_feathers()
	_update_aim()
	_update_attack(dt, on_floor)
	_update_sub(dt)
	_update_swap(dt)
	for d in RodRunes.echo_due(flare_echoes, dt):
		_echo_flare(d)
	since_dash += dt
	combo_t -= dt; dash_cd -= dt; jump_buf -= dt; coyote_t -= dt; inv -= dt; atk_buf -= dt; drop_t -= dt
	set_collision_mask_value(PLATFORM_LAYER, drop_t <= 0.0)
	fall_v = velocity.y
	move_and_slide()
	on_floor = is_on_floor()
	if on_floor:
		coyote_t = Tune.f("coyote")
		air_jumps_left = int(Tune.f("air_jumps")) + RodRunes.air_jumps(build)  # + Прыжок Финиста
		if not was_on_floor:
			land = clampf(fall_v / Tune.f("land_ref_speed"), 0.2, 1.0)
			Events.hero_acted.emit(&"land", land)
			if atk_t > 0.0 and atk_dir == "down" and not slammed and fall_v > Tune.f("slam_min_fall"):
				_slam()
	was_on_floor = on_floor
	run_ph += dt * (absf(velocity.x) / 26.0 if on_floor else 0.0)
	land = maxf(0.0, land - dt * 5.0)
	throw_t = maxf(0.0, throw_t - dt)
	if swap_t > 0.0:
		swap_t = maxf(0.0, swap_t - dt)
		if _far_node != null:
			_far_node.queue_redraw()
	for gh: Dictionary in ghosts:
		gh.t -= dt
	ghosts.assign(ghosts.filter(func(gh: Dictionary) -> bool: return gh.t > 0.0))
	queue_redraw()

func _on_platform() -> bool:
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var col := c.get_collider()
		if col is CollisionObject2D and (col as CollisionObject2D).get_collision_layer_value(PLATFORM_LAYER):
			return true
	if world and world.room is LevelRoom:
		return (world.room as LevelRoom).oneway_under(position)
	return position.y < Tune.f("ground_y") - 1.0

## True in the recovery of a swing: past the body's hit window ("win" end).
func in_recovery() -> bool:
	if atk_t <= 0.0 or atk_dur <= 0.0:
		return false
	var win: Array = _body().get("win", [0.25, 0.7])
	return 1.0 - atk_t / atk_dur >= float(win[1])

## The strike body row of the main weapon (weapon_bodies.json).
func _body() -> Dictionary:
	if build == null or build.forge.is_empty():
		return weapon.body()
	return build.forged_body(weapon.body(), RunBuild.family_of(weapon), Tune.f("swing_floor"))

## Swing times of the combo: the (forged) body's times over the weapon speed.
func _times() -> Array:
	var out: Array = []
	for x: Variant in _body().get("times", [0.3]):
		out.append(float(x) / weapon.speed())
	return out

## The forge hook `key` for the weapon in hand ({} = none).
func forge_hook(key: String) -> Dictionary:
	return build.forge_hook(RunBuild.family_of(weapon), key) if build and not build.forge.is_empty() else {}

## The charged strike of the weapon in hand (GD-04): its own `hold` (mult ×
## hold_forge_k on top when Горн Сварога gave `charged` too), else the Горн
## `charged` hook; {} = none.
func charged_row() -> Dictionary:
	var cg := forge_hook("charged")
	var own := Weapon.hold_row(_body(), cg, Tune.f("hold_forge_k"))
	return own if not own.is_empty() else cg

func _update_attack(dt: float, on_floor: bool) -> void:
	var b := _body()
	var times: Array = _times()
	_update_charge(dt)
	if charging:
		return
	# A side swing that already hit may be cut short by the next one once its hit
	# window is over (review P1-1: strike cancels strike).
	var can_cancel := atk_t > 0.0 and atk_dir == "side" and not hit_set.is_empty() and in_recovery()
	if atk_buf > 0.0 and dash_t <= 0.0 and (atk_t <= 0.0 or can_cancel):
		atk_dir = "up" if _held(&"move_up") else ("down" if _held(&"move_down") and not on_floor else "side")
		combo = (combo % times.size()) + 1 if atk_dir == "side" and combo_t > 0.0 else 1
		atk_t = float(times[combo - 1]) * (1.0 if atk_dir == "side" else Tune.f("vertical_strike_time_mult")) \
			/ build.value("stribog_p", "swing", 1.0)
		atk_dur = atk_t
		combo_t = atk_t + Tune.f("combo_window")
		hit_set.clear()
		slammed = false
		_quaked = false
		atk_buf = 0.0
		charged_now = false
		var fh := forge_hook("fin_hits")
		_fin_hits_left = int(fh.get("n", 1)) - 1 if not fh.is_empty() and combo == times.size() and atk_dir == "side" else 0
		_fin_hits_t = float(fh.get("gap", 0.15))
		_fin_hits_gap = _fin_hits_t
		_reset_moves()
		if powers and atk_dir == "side":
			powers.on_swing()
		Events.hero_acted.emit(&"swing", float(combo))
		if atk_dir == "side":
			velocity.x += face * float(b.lunge)
			if combo == times.size():
				_start_fin_move(b)
	if _mv_t > 0.0:
		# the last tick covers only what is left; then the mover stops dead, or its
		# speed was left on the hero and dash_slash slid ~320 px instead of 220
		velocity.x = _mv_v * minf(dt, _mv_t) / maxf(dt, 0.0001)
		_mv_t -= dt
		if not is_nan(_mv_from):
			# dash_slash leaves the dash's ghosts, so the cut path reads
			ghosts.append({ "p": position, "t": Tune.f("ghost_life"), "face": face })
	elif _mv_v != 0.0:
		velocity.x = 0.0
		_mv_v = 0.0
	if atk_t > 0.0:
		atk_t -= dt
		if _fin_hits_left > 0:
			# Серповая буря / a spin: the whirl hits again every gap seconds.
			_fin_hits_t -= dt
			if _fin_hits_t <= 0.0:
				_fin_hits_left -= 1
				_fin_hits_t = _fin_hits_gap
				hit_set.clear()
		if spin_t > 0.0:
			spin_t -= dt
			if spin_t <= 0.0 or atk_t <= 0.0:
				_end_spin()
		var k := 1.0 - atk_t / atk_dur
		if atk_dir == "down":
			match String(_body().get("down", "pogo")):
				"dive":  # spear: 45° forward dive
					velocity.y = maxf(velocity.y, Tune.f("dive_speed") * k)
					velocity.x = face * Tune.f("dive_speed") * k
				"slam":  # hammer: falls hard, the landing slams
					velocity.y = maxf(velocity.y, Tune.f("down_fall") * Tune.f("slam_fall") * k)
				_:
					velocity.y = maxf(velocity.y, Tune.f("down_fall") * k)
		var win: Array = b.win
		if _reap and not _reap_front and k >= (float(win[0]) + float(win[1])) * 0.5:
			# reap: the back cut is done, the front one may hit everyone again
			_reap_front = true
			hit_set.clear()
		if _reap and _reap_front and _reap_step != 0.0 and k >= float(win[1]):
			# reap: the hero steps back after the front cut, so it reaches the foe in
			# contact (stepping first put a foe at +46 px out of reach, QA-03)
			var f: Dictionary = b.get("fin") if b.get("fin") is Dictionary else {}
			_mv_t = float(f.get("dur", 0.1))
			_mv_v = -face * _reap_step / maxf(_mv_t, 0.01)
			_reap_step = 0.0
		if (k > win[0] and k < win[1]) or (atk_dir == "down" and k > win[0]) or spin_t > 0.0:
			_strike_hits()

## Clears the own-moveset state of the previous swing (GD-04).
func _reset_moves() -> void:
	if spin_t > 0.0:
		_end_spin()
	_mv_t = 0.0
	_mv_v = 0.0
	_mv_from = NAN
	_reap = false
	_reap_front = false
	_reap_step = 0.0

## The finisher of an own moveset (weapons.json moves.fin, GD-04) as its swing
## starts: dash_slash (a dash of px over dur s through enemies, iframes s of
## i-frames, the path is hit), reap (behind, then in front; then the hero
## steps back px over dur s), spin (Weapon.fin_type).
func _start_fin_move(b: Dictionary) -> void:
	var f: Dictionary = b.get("fin") if b.get("fin") is Dictionary else {}
	match Weapon.fin_type(b):
		"dash_slash":
			_mv_t = float(f.get("dur", 0.12))
			_mv_v = face * float(f.get("px", 220.0)) / maxf(_mv_t, 0.01)
			_mv_from = position.x
			inv = maxf(inv, float(f.get("iframes", 0.0)))
		"reap":
			_reap = true
			_reap_step = float(f.get("back", 60.0))  # played after the front cut
		"spin":
			_start_spin(f)

## A spin (GD-04 fin / hold `spin`): dur s, a hit every tick s worth k ×
## strike_dmg, the hero walks at move ×; pull_end pulls enemies in at the end.
func _start_spin(row: Dictionary) -> void:
	var dur := float(row.get("dur", 0.6))
	var tick := maxf(float(row.get("tick", 0.15)), 0.02)
	atk_dir = "side"
	atk_t = dur
	atk_dur = dur
	combo_t = dur + Tune.f("combo_window")
	spin_t = dur
	_spin_k = float(row.get("k", 0.5))
	_spin_move = float(row.get("move", 1.0))
	_spin_pull = bool(row.get("pull_end", false))
	_spin_kb = float(row.get("kb", 1.0))
	_fin_hits_left = int(floorf(dur / tick + 0.001)) - 1
	_fin_hits_t = tick
	_fin_hits_gap = tick
	hit_set.clear()

func _end_spin() -> void:
	spin_t = 0.0
	_fin_hits_left = 0
	if _spin_pull:
		_spin_pull = false
		_pull_in()

## Горн Сварога charged strike (gods-expansion §3.12): holding the strike key
## after a side swing charges for `hold` s (a ring grows); releasing after a full
## charge plays the charged strike (a finisher); an earlier release cancels the
## charge and plays the tap as the next combo swing (a tap after a swing must not
## be eaten by an own hold, QA-03 / GD-04). A dash cancels.
func _update_charge(dt: float) -> void:
	var cg := charged_row()
	if cg.is_empty() or dash_t > 0.0 or flare_t > 0.0:
		charging = false
		return
	if not charging:
		if atk_t <= 0.0 and combo_t > 0.0 and atk_dir == "side" and not charged_now and _held(&"strike") and is_on_floor():
			charging = true
			charge_t = 0.0
			atk_buf = 0.0
		return
	charge_t += dt
	atk_buf = 0.0
	if _held(&"strike"):
		return
	charging = false
	if charge_t < float(cg.get("hold", 0.5)):
		atk_buf = Tune.f("strike_buffer")
		return
	_fire_charged(cg)

func _fire_charged(cg: Dictionary) -> void:
	var b := _body()
	charged_now = true
	atk_dir = "side"
	combo = (b.mult as Array).size()
	_reset_moves()
	if String(cg.get("type", "")) == "spin":
		# Вихрь-серпы' own hold (GD-04): the spin, its ticks hit as the charged strike
		_start_spin(cg)
		_quaked = true
		Events.hero_acted.emit(&"swing", float(combo))
		return
	atk_t = float(cg.get("time", 0.3))
	atk_dur = atk_t
	combo_t = atk_t + Tune.f("combo_window")
	hit_set.clear()
	slammed = false
	_quaked = cg.has("quake_r") or cg.has("vault") or cg.has("throw")
	_fin_hits_left = 0
	var lunge := float(cg.get("lunge", 0.0))
	velocity.x += face * (lunge if lunge > 0.0 else float(b.get("lunge", 100.0)) * 1.5)
	if bool(cg.get("iframes", false)):
		inv = maxf(inv, atk_t)
	var base := Tune.f("strike_dmg") * float(cg.get("mult", 2.0)) * weapon.dmg_mult()
	if world:
		world.add_shake(Tune.f("shake_finisher") * 1.5)
		world.add_ring(position - Vector2(0, H * 0.5), 70.0)
	Events.hero_acted.emit(&"swing", float(combo))
	if cg.has("throw") and powers:
		powers.throw_sickles(cg.throw, Tune.f("strike_dmg") * weapon.dmg_mult())
	var ring := 0.0
	var k := 0.0
	var stun := float(cg.get("stun", 0.0))
	if cg.has("quake_r"):
		ring = float(cg.quake_r)
		k = float(cg.get("quake_k", 1.0))
	if cg.has("vault"):
		var v: Dictionary = cg.vault
		velocity.y = float(v.get("vy", -520))
		ring = float(v.get("ring", 160))
		k = float(v.get("k", 2.0)) / maxf(float(cg.get("mult", 2.0)), 0.01)
		stun = float(v.get("stun", 0.5))
	if ring > 0.0:
		if world:
			world.add_ring(position, ring)
		for e: Enemy in living_enemies():
			if absf(e.position.x - position.x) > ring or e.flies:
				continue
			var hit := Hit.make(Hit.Kind.SLAM, base * k, position.x, Tune.f("knockback"))
			hit.source = self
			hit.stun = stun
			_rune_strike(hit, true)
			e.hurt(hit)

## Reach of the main weapon in px with the «Широкий взмах» rune.
func strike_reach() -> float:
	var r := float(_body().get("reach", 78.0)) * weapon.reach_mult() * (build.value("arc", "reach", 1.0) if build else 1.0)
	if charged_now:
		var cg := charged_row()
		if cg.has("reach_px"):  # an own hold sets its reach in px
			r = float(cg.reach_px) * weapon.reach_mult() * (build.value("arc", "reach", 1.0) if build else 1.0)
		else:
			r *= float(cg.get("reach", 1.0))
	return r

## Every hit rectangle of the current swing: the front one (strike_rect) and,
## for a both-sides swing (Коромысло, the sickles' whirl finisher), its mirror.
func strike_rects() -> Array[Rect2]:
	var r := strike_rect()
	var out: Array[Rect2] = [r]
	var mirror := Rect2(2.0 * position.x - r.end.x, r.position.y, r.size.x, r.size.y)
	if atk_dir == "side" and _reap:
		# reap (GD-04): the cut behind first, then the one in front
		if not _reap_front:
			out[0] = mirror
		return out
	if atk_dir == "side" and (weapon.mech() == "both_sides" or back_strike() or spin_t > 0.0 or (bool(_body().get("fin_both", false)) \
			and DamageRules.is_finisher(combo, (_body().get("mult", [1]) as Array).size()))):
		out.append(mirror)
	if atk_dir == "side" and not is_nan(_mv_from):
		# dash_slash: the path of the dash is cut too
		out.append(Rect2(minf(_mv_from, position.x), r.position.y, absf(position.x - _mv_from), r.size.y))
	return out

## Четыре лика (gods-expansion §3.10): side strikes also hit behind the hero.
func back_strike() -> bool:
	return build != null and build.slot_god("strike") == "svyatovit"

## Hit box of a strike up or down (fix-plan P1-15) at feet `at`, facing `f`,
## vertical reach `vr`, for the body's `mode`: up default / poke (narrow, ×1.3
## tall) / sweep (wide); down pogo (under) / dive (forward-down 45°) / slam
## (wide under). Pure.
static func vertical_box(dir: String, mode: String, at: Vector2, f: int, vr: float) -> Rect2:
	if dir == "up":
		match mode:
			"poke":
				return Rect2(at.x - 22.0 + f * 20.0, at.y - H - vr * 1.3, 44.0, H + vr * 1.3 + 4.0)
			"sweep":
				return Rect2(at.x - 90.0 + f * 20.0, at.y - H - vr * 0.8, 180.0, H + vr * 0.8 + 4.0)
		return Rect2(at.x - 40.0 + f * 26.0, at.y - H - vr, 80.0, H + vr + 4.0)
	match mode:
		"dive":
			return Rect2(at.x if f > 0 else at.x - vr - 30.0, at.y - 30.0, vr + 30.0, vr + 30.0)
		"slam":
			return Rect2(at.x - 70.0, at.y - 20.0, 140.0, vr * 0.7 + 20.0)
	return Rect2(at.x - 40.0, at.y - 20.0, 80.0, vr + 20.0)

## The strike's hit rectangle in world space, for the current direction and the
## body's box (side, spear line, hammer high, staff 200° arc).
func strike_rect() -> Rect2:
	var reach := strike_reach()
	var vr := reach * 0.9 + 20.0
	if atk_dir != "side":
		return vertical_box(atk_dir, String(_body().get(atk_dir, "")), position, face, vr)
	var x0 := position.x if face > 0 else position.x - reach - 12.0
	var box := String(_body().get("box", "side"))
	if charged_now:
		box = String(charged_row().get("box", box))
	match box:
		"line":
			return Rect2(x0, position.y - 56.0, reach + 12.0, 46.0)
		"high":
			return Rect2(x0, position.y - H - 54.0, reach + 12.0, H + 60.0)
		"arc":
			# 200° arc: the front half plus 10° past the vertical behind the hero.
			var back := reach * sin(deg_to_rad((float(_body().get("arc_deg", 200)) - 180.0) / 2.0))
			var left := position.x - back if face > 0 else position.x - reach - 12.0
			return Rect2(left, position.y - H - reach * 0.6, reach + 12.0 + back, H + reach * 0.6 + 6.0)
	return Rect2(x0, position.y - H - 14.0, reach + 12.0, H + 20.0)

func _strike_hits() -> void:
	var b := _body()
	var rects := strike_rects()
	var mult: Array = b.mult
	combo = clampi(combo, 1, mult.size())
	var fin := DamageRules.is_finisher(combo, mult.size())
	var fin_kb := float(b.fin_kb) if b.has("fin_kb") else Tune.f("finisher_knockback_mult")
	if fin and atk_dir == "side" and not _quaked:
		_quaked = true
		_finisher_extras()
	for e: Enemy in _enemies():
		if e in hit_set or e.dead:
			continue
		if not rects.any(func(r: Rect2) -> bool: return r.intersects(e.hurt_rect())):
			continue
		hit_set.append(e)
		var base := DamageRules.strike_damage(Tune.f("strike_dmg"), mult, combo) * weapon.dmg_mult() * _mech_mult(e)
		if spin_t > 0.0:
			base = Tune.f("strike_dmg") * _spin_k * weapon.dmg_mult() * _mech_mult(e)
		elif charged_now:
			base = Tune.f("strike_dmg") * float(charged_row().get("mult", 2.0)) * weapon.dmg_mult() * _mech_mult(e)
		base *= build.yar_mult("strike", hp, Legacy.max_hp()) * build.level_k("strike", Tune.data)  # rune level, balance pass 3
		base *= Legacy.strike_k(fin, e.boss)  # Родовое древо: Рука рода, Третий удар, На хозяина
		# Crit by condition (overhaul plan Б-3).
		var cm := CritRules.mult(crit_row(), crit_ctx(e))
		base *= cm
		# Четыре лика: an enemy only behind the hero takes back_k (full with a both-sides weapon).
		if back_strike() and weapon.mech() != "both_sides" and atk_dir == "side" and signf(e.position.x - position.x) != float(face):
			base *= build.slot_value("strike", "back_k", 0.5)
		var hit := Hit.make(Hit.Kind.STRIKE,
			base,
			position.x if atk_dir == "side" else e.position.x - face,
			DamageRules.strike_knockback(Tune.f("knockback"), fin and spin_t <= 0.0, fin_kb) * float(b.get("kb_mult", 1.0)))
		hit.finisher = fin
		if spin_t > 0.0:
			# a spin tick (GD-04) pushes lightly, or the foes fly out of the spin
			hit.kb *= _spin_kb
		hit.source = self
		if cm > 1.0:
			hit.mods["crit"] = true
		hit.pierce = bool(b.get("pierce", false))
		hit.stun = float(b.get("stun", 0.0))
		if fin:
			hit.stun = maxf(hit.stun, float(b.get("fin_stun", 0.0)))
			hit.kb *= float(b.get("fin_kb_x", 1.0))
		if charged_now:
			var cg := charged_row()
			hit.kb *= float(cg.get("kb", 1.0)) if spin_t <= 0.0 else 1.0
			hit.stun = maxf(hit.stun, float(cg.get("stun", 0.0)))
			hit.pierce = hit.pierce or bool(cg.get("pierce", false))
		# Limb zones (limb-zones F1): which part the blade meets on this enemy.
		for r in rects:
			if r.intersects(e.hurt_rect()):
				hit.limb = e.limb_at(r, atk_dir, position.x, not is_on_floor())
				hit.zone = e.limb_zone_at(r, atk_dir, position.x)
				break
		var blocked := DamageRules.shield_blocks(hit, e.hit_view())
		_rune_strike(hit, fin)
		_forge_gods(hit, fin)
		_mech_on_hit(e, hit, fin)
		var was_rooted := e.status.rooted()
		var dealt := e.hurt(hit)
		var dh := forge_hook("double_hit")
		if not dh.is_empty() and powers and dealt > 0.0:
			powers.echo(e, hit.dmg * float(dh.get("k", 0.4)), float(dh.get("gap", 0.08)))
		_rune_after_strike(blocked, was_rooted)
		_gain_hit(Tune.f("charge_f_shield") if blocked else 1.0)
		if weapon.mech() == "rage":
			rage = minf(float(weapon.row().get("cap", 0.6)), rage + float(weapon.row().get("per_hit", 0.04)))
		if atk_dir == "up":
			var lm := float(weapon.row().get("launch", 1.0)) if weapon.mech() == "juggle" else 1.0
			e.launch(Tune.f("launch_speed") * lm)
			if weapon.mech() == "juggle":
				e.set_meta(&"juggled", true)
		if atk_dir == "down" and String(b.get("down", "pogo")) != "slam":
			# the hammer does not bounce: it keeps falling into its slam
			var pk := Tune.f("dive_pogo") if String(b.get("down", "")) == "dive" else 1.0
			velocity.y = -Tune.f("pogo_speed") * pk * (float(weapon.row().get("pogo", 1.0)) if weapon.mech() == "down_boost" else 1.0)
			atk_t = 0.0
			Events.hero_acted.emit(&"pogo", 1.0)
		if world:
			# weight per strike body (review P1-1): hammer heavy, sickles light
			var br := _body()
			var heavy := fin and spin_t <= 0.0  # spin ticks hit as plain strikes
			world.request_hitstop(float(br.get("hitstop", Tune.f("hitstop"))) * (1.5 if heavy else 1.0))
			var sh := float(br.get("shake", Tune.f("shake_hit")))
			world.add_shake(sh * 2.0 if heavy else sh)
		hit_landed.emit(e, dealt)

# ---------------- weapon mechanics (weapons-and-loot §3.3, §3.6) ----------------

## Damage multiplier of the weapon's mechanic and the «Богатырское» affix on `e`.
## This weapon's crit row (Weapon.crit).
func crit_row() -> Dictionary:
	return weapon.crit() if weapon else {}

## The situation CritRules reads for a strike on `e`.
func crit_ctx(e: Enemy) -> Dictionary:
	var bm := e.break_meter()
	return {
		"winding": e.is_winding(), "behind": CritRules.is_behind(position.x, e.position.x, e.face),
		"since_dash": since_dash, "stunned": e.stun > 0.0 or e.status.rooted(),
		"airborne": DamageRules.is_airborne(e.position.y, e.ground(), Tune.f("air_target_margin")),
		"hp_k": e.hp / maxf(e.max_hp, 1.0), "broken": bm != null and bm.broken(), "hero_air": not is_on_floor(),
		"frozen": e.status.rooted(), "since_wall": e.since_wall,
	}

func _mech_mult(e: Enemy) -> float:
	var r := weapon.row()
	var m := 1.0
	match weapon.mech():
		"rage":
			m *= 1.0 + rage
		"execute":
			if e.hp < float(r.get("below", 0.25)) * e.max_hp:
				m *= float(r.get("mult", 2.5))
		"after_dash":
			if since_dash <= float(r.get("window", 0.4)):
				m *= float(r.get("mult", 1.8))
		"vs_held":
			if e.stun > 0.0 or e.status.rooted():
				m *= float(r.get("mult", 1.6))
		"down_boost":
			if atk_dir == "down":
				m *= float(r.get("mult", 2.0))
		"juggle":
			if e.has_meta(&"juggled") and DamageRules.is_airborne(e.position.y, e.ground(), Tune.f("air_target_margin")):
				e.remove_meta(&"juggled")
				m *= float(r.get("mult", 1.5))
	if e.boss:
		m *= float(weapon.affix_row().get("boss", 1.0))
	if e.asleep:
		m *= float(TrophyRules.passive(world, "ambush").get("mult", 1.0))  # Лешачий мох (БС-1)
	return m

## Statuses and marks the weapon adds to a strike `hit` on `e` before it lands.
func _mech_on_hit(e: Enemy, hit: Hit, fin: bool) -> void:
	var r := weapon.row()
	match weapon.mech():
		"perun_fin":
			if fin and e.status.shock >= 1:
				hit.discharge = true
		"last_gods":  # Рогатина Громовника (redesign-plan С-16): the gods of the last runes taken
			var gx := float(charged_row().get("gods_x", 1.0)) if charged_now else 1.0  # GD-04: the own hold ×2
			for g: String in build.recent_gods(int(r.get("gods_n", 2))):
				hit.add_payload(RunBuild.status_payload(_god_status(g), float(r.get("power", 0.4)) * gx, Tune.data))
		"stun_cd":
			var now := float(e.anim)
			if now >= float(e.get_meta(&"flail_next", -1.0)):
				e.set_meta(&"flail_next", now + float(r.get("cd", 1.5)))
				hit.stun = maxf(hit.stun, float(r.get("stun", 0.25)))
		"wall_boost":
			e.slam_boost = { "mult": float(r.get("mult", 2.0)), "r": float(r.get("wave_r", 140)) }
	var a := weapon.affix_row()
	if a.has("god") and roll_rng.randf() < float(a.get("chance", 0.0)):
		hit.add_payload(RunBuild.status_payload(String(a.get("status", "")), float(a.get("amount", 1.0)), Tune.data))

## Once per finisher swing: hammer quake / Чекан wave (on the ground), Вихрь-серпы pull.
func _finisher_extras() -> void:
	var r := weapon.row()
	var fs := forge_hook("fin_shot")
	if powers:
		powers.finisher_cross()  # С-13 «Аркона» (ТЗ SD-05)
	if not fs.is_empty() and powers:
		powers.fin_shots(fs, DamageRules.strike_damage(Tune.f("strike_dmg"), _body().mult, combo) * weapon.dmg_mult())
	if weapon.mech() == "pull":
		_pull_in()
	var q: Dictionary = _body().get("quake", {})
	if q.is_empty() or not is_on_floor():
		return
	var wave := weapon.mech() == "wave"
	var qr := float(r.get("wave_r", 260)) if wave else float(q.get("r", 200))
	if world:
		world.add_ring(position, qr)
		world.add_shake(Tune.f("shake_slam"))
	var base := DamageRules.strike_damage(Tune.f("strike_dmg"), _body().mult, combo) * weapon.dmg_mult()
	for e: Enemy in living_enemies():
		if e.flies or absf(e.position.x - position.x) > qr or not e.on_ground():
			continue
		var hit := Hit.make(Hit.Kind.SLAM, base * float(q.get("k", 0.6)), position.x, Tune.f("knockback") * 0.5)
		hit.source = self
		hit.stun = float(q.get("stun", 0.7))
		if wave:
			# «и удар о землю» (gods-and-runes §3.5): the Strike rune rides the wave.
			_rune_strike(hit, false)
		e.hurt(hit)

## Вихрь-серпы: drags the non-boss enemies within pull_r px to the hero.
func _pull_in() -> void:
	var r := weapon.row()
	var pr := float(r.get("pull_r", 220))
	var stop := float(r.get("pull_stop", 40))
	for e: Enemy in living_enemies():
		var dx := position.x - e.position.x
		if absf(dx) <= pr and not e.boss and absf(dx) > stop:
			e.kb = signf(dx) * (absf(dx) - stop) * float(r.get("pull_k", 6.2))

## The status id a god puts (gods.json wrath_status), "" for Rod / none.
static func _god_status(god: String) -> String:
	if god == "" or god == "rod":
		return ""
	return String((Tune.table("gods").get(god, {}) as Dictionary).get("wrath_status", ""))

## Thorns of Шипастая булава (when hurt, shield included).
func _thorns() -> void:
	var r := weapon.row()
	for e: Enemy in living_enemies():
		if e.center().distance_to(position - Vector2(0, H / 2.0)) > float(r.get("r", 120)):
			continue
		var hit := Hit.make(Hit.Kind.STRIKE, Tune.f("strike_dmg") * float(r.get("k", 1.2)), position.x, Tune.f("knockback"))
		hit.source = self
		hit.add_payload(build.payload("strike", 1.0, Tune.data))
		e.hurt(hit)
	if world:
		world.add_ring(position, float(r.get("r", 120)))

## Копьё Велеса: a cursed enemy that dies blows up once (edge case 13, depth cap).
func _curse_blast(e: Enemy) -> void:
	var r := weapon.row()
	if e.has_meta(&"blasted") or _blasts >= int(r.get("depth", 4)):
		return
	e.set_meta(&"blasted", true)
	_blasts += 1
	var br := float(r.get("blast_r", 140))
	if world:
		world.add_ring(e.position, br)
	for o: Enemy in living_enemies():
		if o == e or o.center().distance_to(e.center()) > br:
			continue
		var hit := Hit.make(Hit.Kind.STATUS, Tune.f("strike_dmg") * float(r.get("blast_k", 1.5)), e.position.x, 0.0)
		hit.source = self
		hit.tag = "curse_blast"
		hit.nested = true
		hit.curse = Tune.f("curse_time") * float(r.get("curse_k", 0.5))
		o.hurt(hit)

# ---------------- weapon slots (weapons-and-loot §3.9) ----------------

# ---------------- two hands (overhaul plan Б-2) ----------------

## Puts `w` into the empty second hand. False when the hand is taken (the
## caller drops `w`) or `w` is not a main weapon.
func take_spare(w: Weapon) -> bool:
	if w == null or w.kind != Weapon.ARM or hands == null or hands.spare != null:
		return false
	hands.spare = w
	weapon_changed.emit(Weapon.ARM)
	return true

## Trades the hands: the swing in progress is cut and the combo starts over.
func swap_hands() -> void:
	var w := weapon
	weapon = hands.spare
	hands.spare = w
	combo = 0
	combo_t = 0.0
	atk_t = 0.0
	rage = 0.0
	charging = false
	swap_dur = float(hands.cfg.get("anim", 0.22))
	swap_t = swap_dur
	SubFx.hit_spark(SubFx.layer(self), position + weapon_hand(), Vector2.UP)
	weapon_changed.emit(Weapon.ARM)
	queue_redraw()
	if _far_node != null:
		_far_node.queue_redraw()

func _update_swap(dt: float) -> void:
	if hands == null:
		return
	if _tap_swap and hands.press():
		swap_hands()
	_tap_swap = false
	hands.tick(dt)

## Puts `w` into its slot and returns what was there (null if empty). Main:
## the combo resets; sub: the cooldown is cleared.
func equip(w: Weapon) -> Weapon:
	var old: Weapon
	if w.kind == Weapon.SUB:
		old = sub
		sub = w
		sub_cd = 0.0
		sub_twice_t = -1.0
	else:
		old = weapon
		weapon = w
		combo = 0
		combo_t = 0.0
		atk_t = 0.0
		rage = 0.0
	weapon_changed.emit(w.kind)
	queue_redraw()
	return old

func _update_sub(dt: float) -> void:
	sub_cd -= dt
	sub_buf -= dt
	if sub == null:
		return
	if sub_twice_t >= 0.0:
		sub_twice_t -= dt
		if sub_twice_t < 0.0:
			SubWeapons.fire(self, sub)
	if sub_buf > 0.0 and sub_cd <= 0.0 and dash_t <= 0.0:
		sub_buf = 0.0
		fire_sub()

## The hand the secondary weapon fires from (world px).
func hand() -> Vector2:
	return position - Vector2(0, H * 0.55)

## Direction of the next shot: the aim while `aim` is held, else by facing.
func shot_dir() -> Vector2:
	return aim_dir if aiming else Vector2(face, 0)

## True when `aim` is held and a weapon of `row` follows it.
func aiming_with(row: Dictionary) -> bool:
	return aiming and AimRules.aimable(row)

## Reads the aim (mouse in world space, right stick, or the scripted point) and
## turns the hero to its side (not mid-dash or mid-swing).
func _update_aim() -> void:
	aiming = _held(&"aim")
	var cursor := fake_aim_point if scripted else get_global_mouse_position()
	var stick := Vector2.ZERO if scripted else Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	aim_dir = AimRules.direction(aiming, aim_pad and not scripted, hand(), cursor, stick, face, Tune.f("aim_stick_deadzone"))
	if aiming and dash_t <= 0.0 and atk_t <= 0.0:
		face = AimRules.face_of(aim_dir, face)

## Tracks the last input device for the aim (mouse vs right stick).
func _input(ev: InputEvent) -> void:
	if ev is InputEventJoypadButton or (ev is InputEventJoypadMotion and absf((ev as InputEventJoypadMotion).axis_value) > 0.3):
		aim_pad = true
	elif ev is InputEventMouseMotion or ev is InputEventMouseButton or ev is InputEventKey:
		aim_pad = false

## Fires the secondary weapon now (cooldown and «Двойное» included). False if
## the slot is empty or cooling down.
func fire_sub() -> bool:
	if sub == null or sub_cd > 0.0:
		return false
	SubWeapons.fire(self, sub)
	sub_cd = sub.cooldown()
	# Жезл-перескок is a cast, longer than a throw (SubFx.wand_pose)
	throw_dur = SubFx.f("wand_time") if sub.id == "boltwand" else Tune.f("throw_anim_time")
	throw_t = throw_dur
	var twice := float(sub.affix_row().get("twice", 0.0))
	if twice > 0.0:
		sub_twice_t = twice
	return true

## Status payload of a secondary-weapon hit: the Strike-slot god at sub_god_k
## (§3.4); {} when the slot is empty or Rod (edge case 8).
func sub_payload() -> Dictionary:
	var st := _god_status(build.slot_god("strike"))
	if st == "":
		return {}
	return RunBuild.status_payload(st, Tune.f("sub_god_k"), Tune.data)

## One secondary-weapon hit on `e`. `with_status` = put the Strike god status
## (spikes: once per placement). Its knockback counts as the hero's (Ослоп).
func sub_hit(e: Enemy, dmg: float, from_x: float, kb: float, stun: float, with_status: bool = true) -> float:
	if e == null or e.dead:
		return 0.0
	# Родовое древо «Меткая рука» and «На хозяина».
	var hit := Hit.make(Hit.Kind.PROJECTILE, dmg * Legacy.mult("sub_dmg") * Legacy.boss_k(e.boss), from_x, kb)
	hit.stun = stun
	hit.source = self
	hit.mods = build.damage_mods(false)
	if sub:  # folk remedy of «Закон нечисти» (СВ-2 У-7, LoreRule)
		hit.mods["lore_tag"] = String(sub.row().get("lore_tag", ""))
	if with_status:
		hit.add_payload(sub_payload())
	if kb > 0.0 and weapon.mech() == "wall_boost":
		e.slam_boost = { "mult": float(weapon.row().get("mult", 2.0)), "r": float(weapon.row().get("wave_r", 140)) }
	var d := e.hurt(hit)
	sub_landed.emit(e, d)
	return d

## Living enemies of the room.
func living_enemies() -> Array[Enemy]:
	var out: Array[Enemy] = []
	if not is_inside_tree():
		return out
	for e in _enemies():
		if not e.dead and not e.navi_hidden:  # law 20: hidden ones are no target
			out.append(e)
	return out

func _slam() -> void:
	slammed = true
	Events.hero_acted.emit(&"ground_slam", 1.0)
	# GD-04: an own moveset's quake sets the slam ring; Молот-прыгун bounces off it.
	var own_q: Dictionary = weapon.moves().get("quake", {}) if weapon.moves().get("quake") is Dictionary else {}
	var sr := float(own_q.get("r", Tune.f("slam_r")))
	if not own_q.is_empty() and weapon.mech() == "down_boost":
		velocity.y = -Tune.f("pogo_speed") * float(weapon.row().get("pogo", 1.0))
		atk_t = 0.0  # the slam is over: the bounce is not pulled down again
		Events.hero_acted.emit(&"pogo", 1.0)
	if world:
		world.add_shake(Tune.f("shake_slam"))
		world.add_ring(position, sr)
	for e: Enemy in _enemies():
		if e.dead:
			continue
		if absf(e.position.x - position.x) < sr and absf(e.position.y - position.y) < Tune.f("slam_reach_y"):
			var hit := Hit.make(Hit.Kind.SLAM, Tune.f("slam_dmg"), position.x, Tune.f("slam_knockback"))
			hit.source = self
			# The ground slam counts as a strike for the Удар slot (gods-and-runes §3.5).
			_rune_strike(hit, false)
			var was_rooted := e.status.rooted()
			e.hurt(hit)
			_rune_after_strike(false, was_rooted)
			_gain_hit(amulet.slam_f())

# ---------------- runes (gods-and-runes §3.5, §3.6) ----------------

## Puts the Удар-slot rune on a strike/slam hit: statuses, Stribog knockback,
## build damage mods (edge, reaper, heat).
func _rune_strike(hit: Hit, fin: bool) -> void:
	hit.mods.merge(build.damage_mods(true), true)
	hit.add_payload(build.payload("strike", 1.0, Tune.data, fin))
	hit.kb *= build.kb_mult("strike")

## After a strike landed: Zhiva shield, «Глубокие корни», «Жаждущий клинок».
func _rune_after_strike(blocked: bool, was_rooted: bool) -> void:
	if build.slot_god("strike") == "zhiva":
		add_shield(build.value(build.slots.strike, "shield", 0.0))
	if was_rooted:
		add_shield(build.value("zhiva_p", "shield_on_rooted", 0.0))
	if not blocked and build.has("thirst"):
		hp = minf(Legacy.max_hp(), hp + Difficulty.heal(build.value("thirst", "heal", 0.0)))

## Shield (F5): sums up to shield_max, the rest is lost.
func add_shield(v: float) -> void:
	if v > 0.0:
		shield = minf(Tune.f("shield_max"), shield + v)

## Rune dash (§3.5 "Общее для слота Рывок"): each enemy passed through once
## takes rune_dash_dmg, the god's status and gives 1 amulet charge.
func _dash_hits() -> void:
	var id: String = build.slots.dash
	if (id == "" and GodLegends.adds(build, "dash").is_empty()) or not is_inside_tree():  # С-13 legends open dash hits
		return
	var me := Rect2(position.x - W / 2.0, position.y - H, W, H)
	for e: Enemy in _enemies():
		if e.dead or e in dash_set or not me.intersects(e.hurt_rect()):
			continue
		dash_set.append(e)
		var dd := Tune.f("rune_dash_dmg") * build.slot_value("dash", "dash_dmg", 1.0) * build.yar_mult("dash", hp, Legacy.max_hp()) * build.level_k("dash", Tune.data)
		var hit := Hit.make(Hit.Kind.DASH, dd, position.x - dash_dir, float(build.row(id).get("dash_kb", 0.0)))
		hit.source = self
		hit.mods = build.damage_mods(false)
		hit.add_payload(build.payload("dash", 1.0, Tune.data))
		e.hurt(hit)
		_gain_hit(1.0)
		# Тёмный путь (gods-expansion §3.8): each dash through enemies costs hp, never below 1.
		var cost := float(build.price(id).get("hp_per_use", 0.0))
		if cost > 0.0 and not _dash_paid:
			_dash_paid = true
			hp = maxf(1.0, hp - cost)
		if bool(build.row(id).get("reset_cd", false)) and powers:
			powers.dog_now()

## «Живая отдача» (F8): at the end of a dash, a shield of zhiva_wave_min+ is
## spent in a wave: shield × k_wave damage and roots within zhiva_wave_r.
func _dash_end() -> void:
	if build.slot_god("dash") == "svyatovit" and powers:
		powers.cross(build.slot_value("dash", "cross_k", 1.0), build.payload("dash", 1.0, Tune.data))
	_zhiva_wave()

func _zhiva_wave() -> void:
	if build.slots.dash != "zhiva_d" or shield < Tune.f("zhiva_wave_min"):
		return
	var dmg := shield * build.value("zhiva_d", "wave", 0.0)
	shield = 0.0
	if world:
		world.add_ring(position, Tune.f("zhiva_wave_r"))
	for e: Enemy in _enemies():
		if e.dead or e.center().distance_to(position - Vector2(0, H / 2.0)) > Tune.f("zhiva_wave_r"):
			continue
		var hit := Hit.make(Hit.Kind.DASH, dmg, position.x, 0.0)
		hit.source = self
		hit.root = Tune.f("root_time")
		e.hurt(hit)

# ---------------- amulet and Flare (GDD amulet-and-flare §3.1-3.3) ----------------

## F1 for one landed hit of source factor `f` with the blade's charge multiplier.
## No charge during the breath.
func _gain_hit(f: float) -> void:
	if flare_t > 0.0 or amulet == null:
		return
	amulet.add_hit(f * (build.value("kindling", "charge", 1.0) if build else 1.0), weapon.charge())

## Добивание (overhaul plan Б-1): killing a broken enemy gives i-frames,
## amulet charge and a light shard (heal). Numbers: tuning.json "break".
func _on_break_finished(_enemy: Node2D) -> void:
	if not is_inside_tree() or dead:
		return
	var b: Dictionary = BreakMeter.make(Tune.data).cfg
	inv = maxf(inv, float(b.finish_inv))
	if amulet:
		amulet.add_flat(float(b.finish_charge))
	hp = minf(Legacy.max_hp(), hp + Difficulty.heal(float(b.finish_heal)))
	Audio.play_at(&"amulet_ready", position)

func _on_enemy_killed(enemy: Node2D, hit: RefCounted) -> void:
	var kc := (amulet.kill_charge() + Legacy.add("kill_charge")) if amulet else 0.0  # + «Голодный огонь»
	if amulet and kc > 0.0 and flare_t <= 0.0 and (not hit is Hit or RodRunes.kill_charges((hit as Hit).mods)):  # echo kills: no charge
		amulet.add_flat(kc)
	if not is_inside_tree() or not enemy is Enemy:
		return
	var e := enemy as Enemy
	match weapon.mech():
		"mara":
			if hit is Hit and (hit as Hit).source == self:
				if dash_t > 0.0:
					hp = minf(Legacy.max_hp(), hp + Difficulty.heal(float(weapon.row().get("heal", 3))))
				dash_cd = 0.0
		"curse_blast":
			if e.status.cursed():
				_curse_blast(e)

## The Flare key: below 100 a fizzle; at 100+ starts the breath. True if started.
func _press_flare() -> bool:
	var p := amulet.try_fire(RodRunes.linger_keep(build, amulet.ready_at()))  # Тлеющий остаток
	if p <= 0.0:
		return false
	flare_p = p * build.yar_mult("flare", hp, Legacy.max_hp()) * build.level_k("flare", Tune.data)  # rune level, balance pass 3
	if build.slot_god("flare") == "chernobog":
		flare_p *= build.slot_value("flare", "power", 1.0)
	flare_p *= Legacy.mult("flare_dmg")  # Родовое древо «Ярый свет»
	flare_element = build.flare_element()
	flare_t = Tune.f("flare_windup")
	atk_t = 0.0
	atk_buf = 0.0
	if world:
		world.request_slow(Tune.f("flare_slow"), flare_t)
	return true

## One tick of the breath: frozen in place (real time, not the slowed world's).
func _breath(dt: float) -> void:
	velocity = Vector2.ZERO
	flare_t -= dt
	if flare_t <= 0.0:
		flare_t = 0.0
		_release_flare()
	queue_redraw()

func _release_flare() -> void:
	inv = maxf(inv, Tune.f("flare_iframes"))
	if amulet.shape() == "knot":
		Flare.detonate_knots(get_tree())
	var f := Flare.new()
	f.setup(self, amulet.row, amulet.shape(), flare_p, flare_element)
	flare_released.emit(f)
	if world:
		world.add_child(f)
	elif get_parent():
		get_parent().add_child(f)
	FlareElement.apply_to_hero(flare_element, self, f.touched(), Tune.data, build)
	_flare_gods()
	RodRunes.echo_schedule(flare_echoes, build, f.chest, flare_p, flare_element, false)
	Events.flare_fired.emit(amulet.shape(), flare_p)

## Эхо Вспышки (SD-04): the queued echo `d` fires where the Flare was, weaker
## and smaller, same shape and element; no breath, no world slow, no hero
## element effects. Its hits carry mods.echo, so it never charges the amulet
## and never echoes again.
func _echo_flare(d: Dictionary) -> void:
	if dead or amulet == null:
		return
	var f := Flare.new()
	f.setup(self, amulet.row, amulet.shape(), float(d.p), String(d.element))
	f.chest = d.at
	f.size *= float(d.size)
	f.echo = true
	if world:
		world.add_child(f)
	elif get_parent():
		get_parent().add_child(f)

## Прыжок Финиста from level feather_lvl (SD-04): an air jump sheds feathers,
## feather_k × strike_dmg to every enemy within feather_r, pushed down.
func _moth_feathers() -> void:
	var fe := RodRunes.feathers(build)
	var at := position - Vector2(0, H * 0.5)
	if world:
		world.add_ring(at, float(fe.r))
	for e: Enemy in living_enemies():
		if e.center().distance_to(at) > float(fe.r):
			continue
		var hit := Hit.make(Hit.Kind.PROJECTILE, Tune.f("strike_dmg") * float(fe.k), position.x, 0.0)
		hit.source = self
		e.hurt(hit)
		e.vel.y = maxf(e.vel.y, float(fe.down))

## Горн Сварога god upgrades on a strike `hit` (SD-06): the charged strike
## carries the Strike god's status (Клеймо бога), the first finisher hit of a
## swing charges the amulet by fin_fill (Мехи).
func _forge_gods(hit: Hit, fin: bool) -> void:
	if build == null or build.forge.is_empty():
		return
	if charged_now:
		hit.add_payload(build.forge_god_payload("charged", Tune.data))
	var fill := build.forge_sum("fin_fill")
	if fin and fill > 0.0 and hit_set.size() == 1 and amulet and flare_t <= 0.0:
		amulet.add_flat(fill)

## The Flare-slot rune helpers of gods-expansion: Колесо солнца (disk ring),
## Полдень (sun), Стража Арконы (cross), Стая (dog bites).
func _flare_gods() -> void:
	if powers == null:
		return
	var at := position - Vector2(0, H * 0.5)
	powers.legend_ring(at, flare_p)  # С-13 «Небесное колесо» (ТЗ SD-05)
	match build.slot_god("flare"):
		"khors":
			powers.disk_ring(at, int(build.slot_value("flare", "ring", 6.0)), build.slot_value("flare", "ring_k", 0.5) * Tune.f("flare_dmg") * flare_p)
		"dazhbog":
			powers.add_sun(at, build.slot_value("flare", "sun_r", 260.0), build.slot_value("flare", "sun_time", 4.0))
		"svyatovit":
			powers.cross(build.slot_value("flare", "cross_k", 1.0), build.payload("flare", flare_p, Tune.data))
		"semargl":
			powers.dog_pack(int(build.slot_value("flare", "bites", 3.0)))

func _enemies() -> Array[Enemy]:
	var out: Array[Enemy] = []
	for n in get_tree().get_nodes_in_group("enemies"):
		if n is Enemy:
			out.append(n)
	return out

## The ONLY way to damage the hero (GDD movement-and-combat §3.11, ADR-0002).
## Ignored while dead, invulnerable or dashing. The shield absorbs first; a fully
## absorbed hit gives half the i-frames and nothing else. Returns the hp lost.
## Not yet applied (no source systems): F12 multipliers (ash, tier, armour,
## Iron Will), hub immunity and the "Last Ember" revive.
func hurt(hit: Hit) -> float:
	if dead or inv > 0.0 or dash_t > 0.0 or flare_t > 0.0:
		return 0.0
	if ParryRules.catches(parry_t, hit.kind, hit.source is Enemy):
		_parry_success(hit.source as Enemy)
		return 0.0
	var dmg_in := hit.dmg * (build.hurt_mult() if build else 1.0) * (amulet.mod("hurt_mult") if amulet else 1.0)  # Перекрёсток (С-9)
	dmg_in *= Legacy.hurt_mult()  # Родовое древо «Дубовая кора»
	dmg_in *= DebtMark.take(self)  # долг Кладовика (bestiary §3.5 Кощей 4)
	if build and build.has("svyatovit_p") and position.x != hit.from_x and signf(hit.from_x - position.x) != float(face):
		dmg_in *= build.value("svyatovit_p", "back_hurt", 1.0)
	var split := DamageRules.split_shield(dmg_in, shield)
	shield -= split.x
	if weapon and weapon.mech() == "thorns":
		_thorns()
	if split.y <= 0.0:
		inv = Tune.f("hurt_iframes") * Tune.f("shield_iframes_mult")
		return 0.0
	hp -= split.y
	rage = 0.0
	if amulet:
		amulet.on_health_damage()
	inv = Tune.f("hurt_iframes")
	velocity.x = (signf(position.x - hit.from_x) if position.x != hit.from_x else 1.0) * Tune.f("hurt_knock_x")
	velocity.y = -Tune.f("hurt_knock_y")
	if world:
		world.add_shake(Tune.f("shake_hurt"))
		world.request_hitstop(Tune.f("hitstop_hurt"))
	hurt_taken.emit(split.y, hit)
	Events.player_hurt.emit(split.y, hit)
	_death_check(hit)
	return split.y

## Kills the hero at once, past i-frames and the shield (loot-and-chests §3.6:
## a hit during the Ларец Мары trial). A Нить Мокоши token still keeps the
## hero up, as for any death.
func doom(hit: Hit) -> void:
	if dead:
		return
	hp = 0.0
	_death_check(hit)

## Death at hp 0: a Нить Мокоши token revives (GDD difficulty §3.5), else the
## hero dies.
func _death_check(hit: Hit) -> void:
	if hp <= 0.0 and revives > 0:
		# GDD difficulty §3.5: a Нить Мокоши token keeps the hero up instead of dying.
		var dt := Difficulty.table()
		revives -= 1
		var frac: float = revive_fracs.pop_front() if not revive_fracs.is_empty() else float(dt.get("revive_hp_frac", 0.5))
		hp = Legacy.max_hp() * frac
		inv = float(dt.get("revive_iframes", 2.0))
		revived.emit()
		return
	if hp <= 0.0:
		hp = 0.0
		dead = true
		if world:
			world.request_hitstop(Tune.f("hitstop_player_death"))
		died.emit(hit)

# ---------------- parry (GDD parry) ----------------

## True while the parry window is open.
func parrying() -> bool:
	return parry_t > 0.0

## Pose hint for the hero visual: "parry" (window open), "parry_hit" (just
## caught a blow), "parry_open" (whiff lock) or "" (none).
func parry_pose() -> String:
	if parry_fx > 0.0:
		return "parry_hit"
	if parry_t > 0.0:
		return "parry"
	if parry_lock > 0.0:
		return "parry_open"
	return ""

## Opens the parry window now if allowed (also called by scripted checks).
func start_parry() -> bool:
	# the recovery of a swing (after its hit window) may be cut by a parry (P1-1)
	if dead or not ParryRules.can_start(parry_cd, parry_lock, dash_t > 0.0, atk_t > 0.0 and not in_recovery()):
		return false
	atk_t = 0.0
	parry_t = Tune.f("parry_window")
	parry_cd = Tune.f("parry_cooldown")
	Audio.play_at(&"parry_start", position)
	parry_started.emit()
	return true

func _update_parry(dt: float) -> void:
	parry_cd = maxf(0.0, parry_cd - dt)
	parry_lock = maxf(0.0, parry_lock - dt)
	parry_fx = maxf(0.0, parry_fx - dt)
	if _tap_parry:
		start_parry()
	_tap_parry = false
	var r := ParryRules.tick_window(parry_t, dt)
	parry_t = float(r.left)
	if bool(r.whiff):
		parry_lock = Tune.f("parry_whiff_lock")
		Audio.play_at(&"parry_whiff", position)
		parry_whiffed.emit()

## An enemy shot reached the hero (GDD parry §3.5, P5-P7): inside the window it
## is reflected back at its shooter (or straight back) and counts as a parry
## with result "reflect". Returns true when reflected (the shot does not hit).
func reflect_shot(s: EnemyShot) -> bool:
	if dead or not ParryRules.reflects(parry_t, s.reflected):
		return false
	var shooter := s.source as Enemy
	var alive := shooter != null and is_instance_valid(shooter) and not shooter.dead
	var v := ParryRules.reflect_velocity(s.position, s.vel, alive, shooter.center() if alive else Vector2.ZERO, Tune.data)
	s.reflect(v, ParryRules.reflect_damage(s.dmg, Tune.data), self)
	if world and world.nav_light:
		world.nav_light.spark(s.position)
	_parry_fx_common()
	parry_succeeded.emit(shooter if alive else null, "reflect")
	queue_redraw()
	return true

## A frost needle of Снежница hit the hero (bestiary §3.4, B5): +1 mark; at
## frost_marks the hero freezes for freeze_time s, then freeze_guard s without
## marks. Returns true when this mark froze him.
func add_frost() -> bool:
	if dead:
		return false
	# Последний сноп (БС-1): only `mult` of the marks land (a running share).
	var cold := TrophyRules.passive(world, "cold")
	if not cold.is_empty():
		_frost_share += float(cold.get("mult", 1.0))
		if _frost_share < 1.0:
			return false
		_frost_share -= 1.0
	var n := FrostRules.add_mark(frost, int(Tune.f("frost_marks")), freeze_guard_t, frozen_t)
	if n == frost:
		return false
	frost = n
	frost_clock = 0.0
	if FrostRules.freezes(frost, int(Tune.f("frost_marks"))):
		frost = 0
		frozen_t = Tune.f("freeze_time")
		freeze_guard_t = Tune.f("freeze_guard") + frozen_t
		parry_t = 0.0
		Audio.play_at(&"hero_freeze", position)
		return true
	return false

func _tick_frost(dt: float) -> void:
	freeze_guard_t = maxf(0.0, freeze_guard_t - dt)
	if frozen_t > 0.0:
		frozen_t -= dt
		if frozen_t <= 0.0:
			frozen_t = 0.0
			Audio.play_at(&"freeze_shatter", position)
	var d := FrostRules.decay_tick(frost, frost_clock, Tune.f("frost_decay"), dt)
	frost = int(d.x)
	frost_clock = d.y

func _parry_success(e: Enemy) -> void:
	# Отражённый свет (overhaul plan Б-10): the clash strikes a short light.
	# CD-01 (r4): the spark lights BEFORE the parry is decided, so a parried Навья
	# in the dark is revealed and caught like any other (nav_light.parry_reveals).
	var lit_first := world != null and world.nav_light != null and bool(world.nav_light.cfg.get("parry_reveals", true))
	if lit_first:
		world.nav_light.spark(position + Vector2(face * 30.0, -H * 0.62))
	var res := e.parried(position.x)
	if world and world.nav_light and not lit_first:
		world.nav_light.spark(position + Vector2(face * 30.0, -H * 0.62))
	_parry_fx_common()
	parry_succeeded.emit(e, res)
	queue_redraw()

## The shared part of a caught blow and a reflected shot (parry §3.3 item 3).
func _parry_fx_common() -> void:
	parry_t = 0.0
	parry_cd = 0.0
	parry_fx = Tune.f("parry_fx_time")
	parry_count += 1
	inv = maxf(inv, Tune.f("parry_window"))
	if world:
		world.request_hitstop(Tune.f("parry_hitstop"))
		world.add_shake(Tune.f("parry_shake"))
	Audio.play_at(&"parry_clang", position)

## Parry guard arc: a bright arc in front while the window is open.
func _draw_parry() -> void:
	if parry_t <= 0.0:
		return
	var at := Vector2(face * 22.0, -H * 0.55)
	if visual != null and visual.has_method("hand_point"):
		# contact point on the weapon in the hand (the drawn hero's guard pose)
		var a := _blade_angle()
		var reach := minf(weapon.reach() * 0.72 * 0.55, 40.0) if weapon else 30.0
		at = visual.call("hand_point") + Vector2(cos(a) * face, sin(a)) * reach
	if parry_t > 0.0:
		var k := parry_t / maxf(Tune.f("parry_window"), 0.01)
		PaintFx.arc(self, at, 26.0, -PI * 0.5 * face - 1.0, -PI * 0.5 * face + 1.0, 14, Color(0.85, 0.95, 1.0, 0.5 + 0.5 * k), 4.0)
	# The catch burst itself is drawn by the VFX layer (Vfx.parry_burst).

# ---------------- drawing (placeholder art until the asset pass) ----------------
const CLOAK := Color("#2f4a52")
const CLOAK_DARK := Color("#1d3036")
const SKIN := Color("#d9c7a3")
const BLADE := Color("#e8f1f2")
const GLOW := Color("#ffd27a")

func _draw() -> void:
	_draw_parry()
	if _far_node != null:
		_far_node.queue_redraw()
	if visual != null:
		# Until each weapon has its rig sprite, the weapon and chain bolts stay
		# procedural over the rig (the rig's own stick sprite is hidden).
		_draw_shield()
		if not visual.get("bakes_weapon"):
			_draw_blade()
		_draw_throw_item()
		return
	for gh: Dictionary in ghosts:
		var gp: Vector2 = gh.p - position
		PaintFx.rect(self, Rect2(gp.x - W / 2.0, gp.y - H, W, H), Color(0.6, 0.85, 0.9, gh.t * 1.4))
	var spin := 0.0
	if dash_t > 0.0 and rolling:
		spin = (1.0 - dash_t / dash_dur) * TAU * face
	var squash := 1.0 - land * 0.18
	draw_set_transform(Vector2(0, -H * 0.45 * squash), spin, Vector2(face * (2.0 - squash), squash))
	var bob := sin(run_ph) * 2.0 if is_on_floor() else 0.0
	var flash := inv > 0.0 and dash_t <= 0.0 and int(inv * 20.0) % 2 == 0
	var cl := CLOAK.lerp(Color.WHITE, 0.5) if flash else CLOAK
	# legs
	var stride := sin(run_ph) * 9.0 if is_on_floor() else 4.0
	PaintFx.line(self, Vector2(-4, 14), Vector2(-4 + stride, 29), CLOAK_DARK, 6.0)
	PaintFx.line(self, Vector2(4, 14), Vector2(4 - stride, 29), CLOAK_DARK, 6.0)
	# cloak body
	PaintFx.colored_polygon(self, PackedVector2Array([Vector2(-13, 16), Vector2(-9, -14 + bob), Vector2(9, -14 + bob),
		Vector2(15, 16), Vector2(4, 12), Vector2(-4, 18)]), cl)
	# hood and face
	PaintFx.circle(self, Vector2(1, -20 + bob), 11.0, cl)
	PaintFx.circle(self, Vector2(5, -19 + bob), 6.0, SKIN.darkened(0.55))
	PaintFx.circle(self, Vector2(7, -20 + bob), 1.8, GLOW)
	# lantern at the hip
	PaintFx.line(self, Vector2(-8, 2), Vector2(-11, 10), CLOAK_DARK, 2.0)
	PaintFx.circle(self, Vector2(-11, 13), 4.5, GLOW)
	var fill := clampf(amulet.charge / amulet.ready_at(), 0.0, 1.5) if amulet else 0.0
	PaintFx.circle(self, Vector2(-11, 13), 9.0 + 6.0 * fill, Color(GLOW, 0.18 + 0.2 * fill))
	if flare_t > 0.0:
		var k := flare_t / maxf(Tune.f("flare_windup"), 0.01)
		PaintFx.arc(self, Vector2(-11, 13), 12.0 + 80.0 * k, 0.0, TAU, 32, Color(GLOW, 0.9), 3.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_shield()
	_draw_blade()

func _draw_shield() -> void:
	if shield > 0.0:
		# Zhiva shield (§3.14): green ring around the hero.
		PaintFx.arc(self, Vector2(0, -H / 2.0), H * 0.75, 0.0, TAU, 40, Color("#9ff0b0", 0.4 + 0.5 * shield / maxf(Tune.f("shield_max"), 1.0)), 3.0)

## Weapon angle in the parry poses per strike body: [guard, caught, whiffed].
## Same angles as PARRY in tools/asset-pipeline/hero2d/poses.py (drawn hero).
const PARRY_BLADE: Dictionary = {
	"blade": [-0.3, -0.65, 0.5], "hammer": [-1.45, -0.35, 1.0], "spear": [-1.15, -1.4, 0.35],
	"staff": [-1.05, -1.3, 0.4], "sickles": [-1.0, -1.3, 0.4],
}

## Rest angle of the weapon per body, radians (0 = forward, +down, -up), for
## visuals without forearm data (the rig).
const IDLE_ANGLE: Dictionary = { "spear": -1.3, "staff": -1.25, "hammer": -1.0, "blade": 0.7 }
## The drawn hero lays the weapon ACROSS the fist: forearm angle - PI/2 plus a
## wrist turn per body (developer report 2026-11-28: the club hung along the leg
## out of an empty fist). `rest` at rest and on the move; side swings of the
## short bodies turn the wrist from `swing0` to `swing1` over the move.
const GRIP_WRIST: Dictionary = {
	"blade": { "rest": 0.35, "swing0": 0.2, "swing1": 1.3 },
	"hammer": { "rest": -0.25, "swing0": 0.0, "swing1": 1.4 },
	"sickles": { "rest": 0.45, "swing0": 0.2, "swing1": 1.3 },
	"spear": { "rest": -0.75 },
	"staff": { "rest": -0.7 },
}

## Weapon angle across the drawn fist (facing right), NAN when the visual has
## no forearm data or the body has no grip row for this moment.
func _grip_angle(k: float = -1.0) -> float:
	if visual == null or not visual.has_method("hand_dir") or weapon == null:
		return NAN
	if atk_t <= 0.0 and visual.has_method("grip_angle"):
		# whole-frame sheets: the drawn fist's rod gives the angle itself
		var held := float(visual.call("grip_angle", k))
		if not is_nan(held):
			return held
	var g: Dictionary = GRIP_WRIST.get(weapon.body_id(), GRIP_WRIST.blade)
	var wrist := float(g.get("rest", 0.0))
	if atk_t > 0.0:
		if atk_dir != "side" or not g.has("swing0"):
			return NAN
		wrist = lerpf(float(g.swing0), float(g.swing1), clampf(1.0 - atk_t / atk_dur, 0.0, 1.0))
	var fa := float(visual.call("hand_dir", k))
	if is_nan(fa):
		return NAN
	return fa - PI / 2.0 + wrist

## The weapon angle drawn in the visual's current frame (the redrawn sheets
## carry it for every move: idle, run, strikes, parry, roll), NAN without.
func _frame_grip() -> float:
	if visual == null or not visual.has_method("frame_grip_angle") or weapon == null:
		return NAN
	return float(visual.call("frame_grip_angle"))

func _blade_angle() -> float:
	var fg := _frame_grip()
	if not is_nan(fg):
		return fg
	var pp := parry_pose()
	if pp != "":
		var row: Array = PARRY_BLADE.get(weapon.body_id(), PARRY_BLADE.blade)
		return float(row[["parry", "parry_hit", "parry_open"].find(pp)])
	if not (dash_t > 0.0 and rolling):
		var ga := _grip_angle(clampf(1.0 - atk_t / atk_dur, 0.0, 1.0) if atk_t > 0.0 else -1.0)
		if not is_nan(ga):
			return ga
	if atk_t <= 0.0:
		if dash_t > 0.0 and rolling:
			return 2.2
		# At rest: short weapons hang down-forward; long ones stand up from the
		# fist, so their tip never sinks into the floor.
		return IDLE_ANGLE.get(weapon.body_id(), 0.9) if weapon else 0.9
	# Linear progress, like the drawn sheet's frames (HeroVisual.choose): an
	# eased angle ran ahead of the arm, so the blade left the fist mid-swing.
	var k := clampf(1.0 - atk_t / atk_dur, 0.0, 1.0)
	match atk_dir:
		# up ends pointing up, down ends pointing down (they pointed backwards)
		"up": return lerpf(0.2, -1.7, k)
		"down": return lerpf(-0.2, 1.65, k)
	match weapon.body_id():
		"spear":
			return lerpf(-0.15, 0.1, k)
		"staff":
			return lerpf(-2.6, 0.9, k) if combo % 2 == 1 else lerpf(1.0, -2.4, k)
		"hammer":
			return lerpf(-2.4, 1.2, k)
	return lerpf(-2.0, 0.9, k) if combo % 2 == 1 else lerpf(1.2, -1.6, k)

## Drawn weapon sprite of a body ("stick" = the starting club), from
## assets/art/sprites/weapons_drawn/weapons_drawn.json: {tex, grip, tip}; {} = none.
static func weapon_art(key: String) -> Dictionary:
	if _weapon_art.is_empty() and FileAccess.file_exists(WEAPON_ART + "weapons_drawn.json"):
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(WEAPON_ART + "weapons_drawn.json"))
		_weapon_art = d if d is Dictionary else {}
	if not _weapon_art.has(key) or not _weapon_art[key] is Dictionary:
		return {}
	var row: Dictionary = _weapon_art[key]
	if not _weapon_tex.has(key):
		var path := WEAPON_ART + String(row.get("file", ""))
		_weapon_tex[key] = load(path) as Texture2D if ResourceLoader.exists(path) else null
	if _weapon_tex[key] == null:
		return {}
	var g: Array = row.get("grip", [0, 0])
	# Scale by the whole length (87 % of it spans `length`), so moving the grip
	# into the middle of the handle does not grow the weapon.
	var whole := float(row.get("tip_px", 1.0)) + float(row.get("back_px", 0.0))
	return { "tex": _weapon_tex[key], "grip": Vector2(float(g[0]), float(g[1])), "tip": whole * 0.87 }

## One weapon sprite: the grip on at, along dir, the tip length px away
## (mirrored across the blade line when facing left).
func _draw_weapon_sprite(art: Dictionary, at: Vector2, dir: Vector2, length: float, tint: Color) -> void:
	var s := length / maxf(float(art.tip), 1.0)
	draw_set_transform(at, dir.angle(), Vector2(s, s * float(face)))
	draw_texture(art.tex as Texture2D, -(art.grip as Vector2), tint)
	draw_set_transform(Vector2.ZERO)

## A finisher prop held in the weapon hand instead of the weapon (BossFinisher):
## {tex: Texture2D, grip: Vector2 (texels), tip: float (texels along +x from the
## grip), len: float (world px the tip spans), rest: float (rad, 0 = forward,
## +down), swing: bool (follow the weapon swing)}. {} = the weapon.
var held_prop: Dictionary = {}

## Drawn height of the hero in world px (the visual's height_px over the camera
## zoom), Player.H without a visual.
func drawn_height() -> float:
	var hp: Variant = visual.get("height_px") if visual != null else null
	if hp == null:
		return H
	return float(hp) / (Tune.f("camera_zoom") if Tune.data.has("camera_zoom") else 1.0)

## The held finisher prop on the weapon hand (see held_prop).
func _draw_held() -> void:
	var a := float(held_prop.get("rest", 0.0))
	if bool(held_prop.get("swing", false)) and atk_t > 0.0 and weapon != null:
		a = _blade_angle()
	elif pose_anim != "":
		# the finisher pose of the redrawn sheets holds the prop at its own angle
		var fg := _frame_grip()
		if not is_nan(fg):
			a = fg
	_draw_weapon_sprite(held_prop, weapon_hand(), Vector2(cos(a) * face, sin(a)), float(held_prop.get("len", 20.0)), held_prop.get("tint", Color.WHITE))

## Node drawing the far fist's weapon behind the body (created with a visual).
var _far_node: Node2D

## Draws the second sickle in the far fist on _far_node (redrawn sheets only),
## and the spare main weapon slung across the back (the second hand, Tab).
func _draw_far_weapon() -> void:
	_draw_spare_back()
	if weapon == null or weapon.body_id() != "sickles" or not held_prop.is_empty() or dead:
		return
	if visual != null and visual.has_method("weapon_visible") and not bool(visual.call("weapon_visible")):
		return
	var far := _far_grip()
	if far.is_empty():
		return
	var art := weapon_art("sickles")
	if art.is_empty():
		return
	var tint := Color.WHITE if weapon.rarity() == "c" else Color.WHITE.lerp(weapon.colour(), 0.3)
	var length := weapon.reach() * 0.72 * 0.9
	var d := Vector2(cos(float(far.a)) * face, sin(float(far.a)))
	var s := length / maxf(float(art.tip), 1.0)
	_far_node.draw_set_transform(far.at, d.angle(), Vector2(s, s * float(face)))
	_far_node.draw_texture(art.tex as Texture2D, -(art.grip as Vector2), tint.darkened(0.25))
	_far_node.draw_set_transform(Vector2.ZERO)

## Grip point and angle of a weapon slung across the back (local): the grip
## low behind the hip, the weapon up and back over the shoulder.
func _back_pose() -> Array:
	var at := Vector2(-12.0 * face, -34.0)
	if visual != null and visual.has_method("body_shift"):
		at += visual.call("body_shift") as Vector2
	return [at, -2.05]

## One main weapon `w` drawn on canvas `ci`: its grip at `at`, at angle `a`
## (the _blade_angle convention), `length_k` of its length, alpha `alpha`.
func _draw_arm(ci: CanvasItem, w: Weapon, at: Vector2, a: float, length_k: float, alpha: float) -> void:
	if w == null:
		return
	var art := weapon_art("stick" if w.id == "stick" else w.body_id())
	if art.is_empty():
		return
	var tint := Color.WHITE if w.id == "stick" or w.rarity() == "c" else Color.WHITE.lerp(w.colour(), 0.3)
	var dir := Vector2(cos(a) * face, sin(a))
	var s := w.reach() * 0.72 * length_k / maxf(float(art.tip), 1.0)
	ci.draw_set_transform(at, dir.angle(), Vector2(s, s * float(face)))
	ci.draw_texture(art.tex as Texture2D, -(art.grip as Vector2), Color(tint, alpha))
	ci.draw_set_transform(Vector2.ZERO)

## The spare main weapon on the back (behind the body), when not mid-swap.
func _draw_spare_back() -> void:
	if hands == null or hands.spare == null or swap_t > 0.0 or dead or not held_prop.is_empty():
		return
	var bp := _back_pose()
	_draw_arm(_far_node, hands.spare, bp[0], float(bp[1]), 0.85, 1.0)

## The hand swap: the weapon leaving the fist swings up over the shoulder onto
## the back while the other comes off the back down into the fist.
func _draw_swap() -> void:
	var k := clampf(1.0 - swap_t / maxf(swap_dur, 0.001), 0.0, 1.0)
	var e := k * k * (3.0 - 2.0 * k)
	var bp := _back_pose()
	var hand := weapon_hand()
	var rest := float(IDLE_ANGLE.get(weapon.body_id(), 0.9))
	var rest_old := float(IDLE_ANGLE.get(hands.spare.body_id(), 0.9))
	# both pass over the head: an arc, not a straight slide
	var lift := Vector2(0, -26.0 * sin(e * PI))
	_draw_arm(self, hands.spare, hand.lerp(bp[0], e) + lift, lerp_angle(rest_old, float(bp[1]) - TAU * 0.5 * e, e), lerpf(1.0, 0.85, e), 1.0 - 0.3 * e)
	_draw_arm(self, weapon, (bp[0] as Vector2).lerp(hand, e) + lift, lerpf(float(bp[1]) - PI, rest, e), lerpf(0.85, 1.0, e), 0.6 + 0.4 * e)

## The secondary weapon in the throwing hand during the throw pose: thrown
## things are wound up behind the head and let go at 45%; the bow, the
## crossbow, the sling, the flute and the bell stay held out front; the wand
## is swung up and thrust forward (SubFx.wand_pose).
func _draw_throw_item() -> void:
	if throw_t <= 0.0 or sub == null or dead:
		return
	var piece := String(SubFx.HELD_PIECE.get(sub.id, ""))
	if piece == "" or not SubFx.has(piece):
		return
	var k := clampf(1.0 - throw_t / maxf(throw_dur, 0.001), 0.0, 1.0)
	var ln := SubFx.held_len(piece)
	var d := shot_dir()
	if sub.id == "boltwand":
		var wp := SubFx.wand_pose(k, d, face, ln)
		SubFx.draw_piece(self, piece, wp.at, ln, float(wp.rot), false, Color(1, 1, 1, 1.0 - smoothstep(0.85, 1.0, k)), Vector2(0.5, SubFx.f("wand_grip")))
		return
	if sub.id in SubFx.KEPT:
		var recoil := -d * 6.0 * sin(clampf(k / 0.4, 0.0, 1.0) * PI)
		var at := Vector2(40.0 * face, -72.0) + d * 6.0 + recoil
		var rot := d.angle() - PI / 2.0 * float(face) if sub.id == "bow" else d.angle()
		if sub.id == "sling":
			rot = -PI / 2.0 + (k * TAU * 2.0) * float(face)
		_draw_facing(piece, at, ln, rot, d.x < 0.0, 1.0 - smoothstep(0.75, 1.0, k))
		return
	if k > 0.45:
		return
	var w := k / 0.45
	var at2 := Vector2(-36.0 * face, -90.0).lerp(Vector2(-20.0 * face, -100.0), minf(w * 1.6, 1.0)).lerp(Vector2(44.0 * face, -76.0), maxf(0.0, w * 1.6 - 0.6))
	var spin := lerpf(-2.4, 0.2, w) * float(face)
	_draw_facing(piece, at2, ln, spin, face < 0, 1.0)

## A SubFx piece in this node's space; mirrored for a hero facing left.
func _draw_facing(piece: String, at: Vector2, ln: float, rot: float, mirror: bool, alpha: float) -> void:
	if mirror and face < 0:
		SubFx.draw_piece(self, piece, at, ln, rot, true, Color(1, 1, 1, alpha))
	else:
		SubFx.draw_piece(self, piece, at, ln, rot, false, Color(1, 1, 1, alpha))

## The far fist of the redrawn sheets: {at: local point, a: angle} for the
## second weapon of a pair (the sickles); {} without per-frame data.
func _far_grip() -> Dictionary:
	if visual == null or not visual.has_method("far_grip_angle"):
		return {}
	var a := float(visual.call("far_grip_angle"))
	if is_nan(a):
		return {}
	return { "at": visual.call("far_hand_point"), "a": a }

## Grip point of the weapon in local space (the rig's hand when it has one).
func weapon_hand() -> Vector2:
	if visual != null and visual.has_method("hand_point"):
		return visual.call("hand_point")
	return Vector2(8.0 * face, -34.0)

## Directions of the weapon over the last `span` of the swing, newest first,
## `n` samples (WeaponSmear). Empty when not swinging.
func swing_dirs(n: int, span: float) -> Array:
	if atk_t <= 0.0 or weapon == null or not held_prop.is_empty():
		return []
	var k := clampf(1.0 - atk_t / atk_dur, 0.0, 1.0)
	var saved := atk_t
	var out: Array = []
	for i in n:
		var kk := maxf(0.0, k - span * float(i) / float(maxi(n - 1, 1)))
		atk_t = atk_dur * (1.0 - kk)
		var aa := _blade_angle()
		out.append(Vector2(cos(aa) * face, sin(aa)))
	atk_t = saved
	return out

func _draw_blade() -> void:
	if visual != null and visual.has_method("weapon_visible") and not bool(visual.call("weapon_visible")):
		return  # the hero has let go of it (death)
	if not held_prop.is_empty():
		_draw_held()
		return
	if swap_t > 0.0 and hands != null and hands.spare != null:
		_draw_swap()
		return
	var hand := weapon_hand()
	var a := _blade_angle()
	var dir := Vector2(cos(a) * face, sin(a))
	var body := weapon.body_id()
	var length := weapon.reach() * 0.72
	if body == "spear" and atk_t > 0.0 and atk_dir == "side" and is_nan(_frame_grip()):
		hand += Vector2(face * 22.0 * sin(clampf(1.0 - atk_t / atk_dur, 0.0, 1.0) * PI), 0)
	var tip := weapon.colour().lerp(BLADE, 0.45)
	var art := weapon_art("stick" if weapon.id == "stick" else body)
	if not art.is_empty():
		var tint := Color.WHITE if weapon.id == "stick" or weapon.rarity() == "c" else Color.WHITE.lerp(weapon.colour(), 0.3)
		_draw_weapon_sprite(art, hand, dir, length, tint)
		if body == "sickles" and _far_grip().is_empty():
			_draw_weapon_sprite(art, Vector2(-6.0 * face, -30.0) + dir * length * 0.3, dir.rotated(2.6 * face), length * 0.75, tint.darkened(0.3))
		# (with far-fist data the second sickle is drawn by _far_node, behind the body)
	else:
		match body:
			"spear":
				PaintFx.line(self, hand - dir * 18.0, hand + dir * (length - 14.0), Color("#6b4a2b"), 4.0)
				PaintFx.colored_polygon(self, PackedVector2Array([hand + dir * length, hand + dir * (length - 18.0) + dir.orthogonal() * 6.0,
					hand + dir * (length - 18.0) - dir.orthogonal() * 6.0]), tip)
			"staff":
				PaintFx.line(self, hand - dir * length * 0.5, hand + dir * length, Color("#8a6a3e"), 5.0)
				PaintFx.circle(self, hand + dir * length, 4.0, tip)
				PaintFx.circle(self, hand - dir * length * 0.5, 4.0, tip)
			"hammer":
				PaintFx.line(self, hand, hand + dir * length, Color("#6b4a2b"), 4.0)
				var hd := hand + dir * length
				var o := dir.orthogonal() * 12.0
				PaintFx.colored_polygon(self, PackedVector2Array([hd - o - dir * 9.0, hd + o - dir * 9.0, hd + o + dir * 9.0, hd - o + dir * 9.0]), tip)
			"sickles":
				PaintFx.line(self, hand, hand + dir * 10.0, Color("#6b4a2b"), 4.0)
				var c := hand + dir * length * 0.55
				PaintFx.arc(self, c, length * 0.45, dir.angle() - 1.2, dir.angle() + 0.9, 10, tip, 3.0)
				PaintFx.arc(self, Vector2(-6.0 * face, -30.0) + dir * length * 0.3, length * 0.32, dir.angle() + 2.0, dir.angle() + 3.6, 8, tip.darkened(0.3), 2.5)
			_:
				PaintFx.line(self, hand, hand + dir * 12.0, Color("#6b4a2b"), 4.0)
				PaintFx.line(self, hand + dir * 12.0, hand + dir * length, Color("#a07a4a") if weapon.id == "stick" else (BLADE if weapon.rarity() == "c" else tip), 3.5)
