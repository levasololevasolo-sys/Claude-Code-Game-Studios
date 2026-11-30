## Unit tests for the art-slice sprite visuals: frame picking by move progress,
## the Трясинник state -> animation map, the hero art switch, and that every
## animation HeroVisual.choose() can return has a rendered sheet.
extends GdUnitTestSuite

func test_frame_for_progress_maps_ends_to_first_and_last() -> void:
	assert_int(HeroSprite.frame_for_progress(0.0, 6)).is_equal(0)
	assert_int(HeroSprite.frame_for_progress(0.5, 6)).is_equal(3)
	assert_int(HeroSprite.frame_for_progress(1.0, 6)).is_equal(5)

func test_frame_for_progress_clamps_out_of_range() -> void:
	assert_int(HeroSprite.frame_for_progress(-0.2, 4)).is_equal(0)
	assert_int(HeroSprite.frame_for_progress(1.7, 4)).is_equal(3)

func test_hero_art_flag_picks_the_sprite_scene() -> void:
	assert_str(Player.visual_scene_path(PackedStringArray(["--hero-art=sprite"]))).is_equal(Player.SPRITE_SCENE)
	# Default: project setting navi/art/hero_art = "drawn"; rig-inspecting checks keep the rig.
	assert_str(Player.visual_scene_path(PackedStringArray([]))).is_equal(Player.DRAWN_SCENE)
	assert_str(Player.visual_scene_path(PackedStringArray(["--hero-art=drawn"]))).is_equal(Player.DRAWN_SCENE)
	assert_str(Player.visual_scene_path(PackedStringArray(["--hero-shots=/tmp", "--hero-art=drawn"]))).is_equal(Player.DRAWN_SCENE)
	# The base check shows the game's own hero (bot QA 2026-11-28).
	assert_str(Player.visual_scene_path(PackedStringArray(["--base-check=/tmp"]))).is_equal(Player.DRAWN_SCENE)
	assert_str(Player.visual_scene_path(PackedStringArray(["--hero-art=rig"]))).is_equal(Player.VISUAL_SCENE)

func test_every_chosen_animation_has_a_sheet() -> void:
	var meta := HeroSprite.load_meta(HeroSprite.SHEETS_JSON)
	var anims: Dictionary = meta.get("anims", {})
	for a in ["idle", "run", "jump", "fall", "roll", "dash", "strike_1", "strike_2", "strike_3",
			"strike_up", "strike_down", "hurt", "death", "flare"]:
		assert_bool(anims.has(a)).override_failure_message("no sheet for %s" % a).is_true()

func test_drawn_hero_has_every_animation_in_every_tier_with_hand_points() -> void:
	var meta := HeroSprite.load_meta("res://assets/art/sprites/hero_drawn/hero_drawn_sheets.json")
	var anims: Dictionary = meta.get("anims", {})
	for a in ["idle", "run", "jump", "fall", "roll", "dash", "strike_1", "strike_2", "strike_3",
			"strike_up", "strike_down", "hurt", "death", "flare",
			"parry_blade", "parry_hammer", "parry_spear", "parry_staff", "parry_sickles"]:
		assert_bool(anims.has(a)).override_failure_message("no drawn sheet for %s" % a).is_true()
		if not anims.has(a):
			continue
		assert_int((anims[a].hand as Array).size()).is_equal(int(anims[a].frames))
		for t in range(1, 6):
			var path := "res://assets/art/sprites/hero_drawn/t%d/hero_%s.png" % [t, a]
			assert_bool(ResourceLoader.exists(path)).override_failure_message("missing %s" % path).is_true()
	assert_int(int(anims.idle.frames)).is_greater_equal(8)
	assert_int(int(anims.run.frames)).is_equal(8)

func test_parry_pose_picks_parry_frames() -> void:
	var s := { "dead": false, "flare_t": 0.0, "flare_dur": 1.0, "dash_t": 0.0, "dash_dur": 1.0, "rolling": false,
		"atk_t": 0.0, "atk_dur": 1.0, "atk_dir": "side", "combo": 1, "on_floor": true, "vx": 0.0, "vy": 0.0,
		"parry": "parry", "parry_t": 0.18, "parry_window": 0.18 }
	var p := HeroVisual.choose(s)
	assert_str(String(p.anim)).is_equal("parry")
	assert_int(HeroSprite.frame_for_progress(p.k, 5)).is_equal(0)
	s.parry_t = 0.0001
	assert_int(HeroSprite.frame_for_progress(HeroVisual.choose(s).k, 5)).is_equal(2)
	s.parry = "parry_hit"
	assert_int(HeroSprite.frame_for_progress(HeroVisual.choose(s).k, 5)).is_equal(3)
	s.parry = "parry_open"
	assert_int(HeroSprite.frame_for_progress(HeroVisual.choose(s).k, 5)).is_equal(4)
	s.parry = ""
	assert_str(String(HeroVisual.choose(s).anim)).is_equal("idle")

func test_parry_sheet_follows_the_weapon_body() -> void:
	var anims := { "parry_blade": {}, "parry_hammer": {} }
	assert_str(HeroSprite.parry_anim("hammer", anims)).is_equal("parry_hammer")
	assert_str(HeroSprite.parry_anim("", anims)).is_equal("parry_blade")
	assert_str(HeroSprite.parry_anim("spear", {})).is_equal("parry")

# Colour pass 2026-11-30: idle held poses, the amulet light and the warm glow.

func test_frame_at_time_holds_each_pose_for_its_duration() -> void:
	var dur := [0.55, 0.35, 0.55, 0.35]
	assert_int(HeroSprite.frame_at_time(0.0, dur, true)).is_equal(0)
	assert_int(HeroSprite.frame_at_time(0.54, dur, true)).is_equal(0)
	assert_int(HeroSprite.frame_at_time(0.56, dur, true)).is_equal(1)
	assert_int(HeroSprite.frame_at_time(0.91, dur, true)).is_equal(2)
	assert_int(HeroSprite.frame_at_time(1.79, dur, true)).is_equal(3)

func test_frame_at_time_loops_or_holds_the_last_pose() -> void:
	var dur := [0.55, 0.35, 0.55, 0.35]
	assert_int(HeroSprite.frame_at_time(1.81, dur, true)).is_equal(0)
	assert_int(HeroSprite.frame_at_time(5.0, dur, false)).is_equal(3)
	assert_int(HeroSprite.frame_at_time(1.0, [], true)).is_equal(0)

func test_t1_idle_breath_lasts_at_least_one_and_a_half_seconds() -> void:
	var rows: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/art/sprites/hero_drawn/hero_drawn_frames.json"))
	# The t1 set may be held back (_held_t1) until its full animation set is
	# drawn; the rule guards whichever t1 set the file carries.
	var t1: Dictionary = rows.get("t1", rows.get("_held_t1", {}))
	var idle: Dictionary = t1.anims.idle
	var total := 0.0
	for d: Variant in idle.get("durations", []):
		total += float(d)
	assert_int((idle.get("durations", []) as Array).size()).is_equal(int(idle.frames))
	assert_float(total).is_greater_equal(1.5)

func test_shared_idle_sheet_breath_lasts_at_least_one_and_a_half_seconds() -> void:
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/art/sprites/hero_drawn/hero_drawn_sheets.json"))
	var idle: Dictionary = meta.anims.idle
	assert_float(float(idle.frames) / float(idle.fps)).is_greater_equal(1.5)

func test_amulet_light_is_dim_at_zero_charge_and_grows_with_it() -> void:
	var cfg: Dictionary = Tune.table("visuals").get("hero_light", {})
	var empty := HeroSprite.amulet_light(0.0, 0.3, cfg).x
	# the old firefly: 0.27 at 0% (0.9 × light_k 0.3)
	assert_float(empty).is_less(0.27)
	var half := HeroSprite.amulet_light(0.5, 0.3, cfg).x
	var full := HeroSprite.amulet_light(1.0, 0.3, cfg).x
	assert_float(half).is_greater(0.0)
	assert_float(full).is_greater(half)

func test_warm_glow_is_off_at_zero_charge_and_full_at_ready() -> void:
	var cfg: Dictionary = Tune.table("visuals").get("hero_light", {})
	assert_float(Atmosphere.glow_alpha(0.1, 0.0, cfg)).is_equal_approx(0.0, 0.0001)
	assert_float(Atmosphere.glow_alpha(0.1, 1.0, cfg)).is_equal_approx(0.1, 0.0001)
	assert_float(Atmosphere.glow_alpha(0.1, 1.5, cfg)).is_equal_approx(0.1, 0.0001)

func test_amulet_colour_is_cool_at_zero_charge_and_gold_at_ready() -> void:
	var cfg: Dictionary = Tune.table("visuals").get("hero_light", {})
	var empty := HeroSprite.amulet_colour(0.0, cfg, Color.RED)
	var full := HeroSprite.amulet_colour(1.0, cfg, Color.RED)
	assert_float(empty.b).is_greater_equal(empty.r)  # not warm at 0%
	assert_float(full.r).is_greater(full.b)  # gold at 100%
	assert_object(HeroSprite.amulet_colour(0.5, {}, Color.RED)).is_equal(Color.RED)
