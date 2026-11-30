## LD-9 level art (ORDER.md section B; tools/asset-pipeline/level_art/
## process_ld9.py): every texture the pieces draw exists, each piece picks its
## art (state / frame) when it is there, and falls back to its procedural
## drawing when the art folder is missing (art_root pointed elsewhere).
extends GdUnitTestSuite

const NO_ART: String = "res://no_such_art_dir/"

## Every file the game loads through PieceArt (rel paths, no extension).
const FILES: Array[String] = [
	"bridge/hero_shield",
	"bridge/span_whole", "bridge/span_crack", "bridge/span_fall",
	"bridge/vent_warn_1", "bridge/vent_warn_2",
	"bridge/vent_burn_1", "bridge/vent_burn_2", "bridge/vent_burn_3", "bridge/vent_burn_4",
	"bridge/fire_river_1", "bridge/fire_river_2", "bridge/fire_river_3", "bridge/fire_river_4",
	"bridge/fire_river_5", "bridge/fire_river_6", "bridge/fire_river_7", "bridge/fire_river_8",
	"koschei/svetets_unlit", "koschei/svetets_lit_1", "koschei/svetets_lit_2", "koschei/svetets_lit_3",
	"koschei/portcullis_closed", "koschei/portcullis_raised",
	"koschei/pendulum_weight", "koschei/pendulum_link",
	"koschei/oak_closed", "koschei/oak_open",
	"koschei/hare_run_1", "koschei/hare_run_2", "koschei/hare_run_3",
	"koschei/hare_run_4", "koschei/hare_run_5", "koschei/hare_run_6",
	"koschei/duck_fly_1", "koschei/duck_fly_2", "koschei/duck_fly_3",
	"koschei/duck_fly_4", "koschei/duck_fly_5", "koschei/duck_fly_6",
	"koschei/egg", "koschei/needle",
	"oak/icon_oak",
]

func test_every_level_art_file_exists_and_loads() -> void:
	for rel in FILES:
		assert_object(PieceArt.tex(rel)).override_failure_message("missing " + rel).is_not_null()

func test_frames_is_empty_when_one_frame_is_missing() -> void:
	assert_int(PieceArt.frames("koschei/svetets_lit", 3).size()).is_equal(3)
	assert_int(PieceArt.frames("koschei/svetets_lit", 4).size()).is_equal(0)

func test_frame_at_loops_over_the_frames() -> void:
	assert_int(PieceArt.frame_at(0.0, 3, 7.0)).is_equal(0)
	assert_int(PieceArt.frame_at(1.0 / 7.0 + 0.001, 3, 7.0)).is_equal(1)
	assert_int(PieceArt.frame_at(3.0 / 7.0 + 0.001, 3, 7.0)).is_equal(0)
	assert_int(PieceArt.frame_at(5.0, 0, 7.0)).is_equal(0)

func test_svetets_shows_the_dark_stand_then_cycles_the_lit_frames() -> void:
	var s: Svetets = auto_free(Svetets.new())
	assert_bool(s.load_art()).is_true()
	assert_str(s.current_tex().resource_path).ends_with("svetets_unlit.webp")
	s.lit = true
	var seen := {}
	for i in 3:
		s._t = (i + 0.5) / Svetets.FLICKER_FPS
		seen[s.current_tex().resource_path] = true
	assert_int(seen.size()).is_equal(3)
	assert_bool(seen.has(s.tex_lit[0].resource_path)).is_true()

func test_svetets_without_art_falls_back() -> void:
	var s: Svetets = auto_free(Svetets.new())
	s.art_root = NO_ART
	assert_bool(s.load_art()).is_false()
	assert_object(s.current_tex()).is_null()

func test_grate_swaps_closed_and_raised_with_its_open_state() -> void:
	var g: LightGrate = auto_free(LightGrate.new())
	assert_bool(g.load_art()).is_true()
	assert_str(g.state_tex().resource_path).ends_with("portcullis_closed.webp")
	g.open = true
	assert_str(g.state_tex().resource_path).ends_with("portcullis_raised.webp")
	g.art_root = NO_ART
	assert_bool(g.load_art()).is_false()
	assert_object(g.state_tex()).is_null()

func test_pendulum_takes_the_weight_and_chain_or_falls_back() -> void:
	var p: ChainPendulum = auto_free(ChainPendulum.new())
	assert_bool(p.load_art()).is_true()
	assert_str(p.tex_weight.resource_path).ends_with("pendulum_weight.webp")
	assert_str(p.tex_link.resource_path).ends_with("pendulum_link.webp")
	p.art_root = NO_ART
	assert_bool(p.load_art()).is_false()
	assert_bool(p.has_art()).is_false()

func test_hero_shield_takes_its_art_or_falls_back() -> void:
	var h: HeroShield = auto_free(HeroShield.new())
	assert_bool(h.load_art()).is_true()
	assert_str(h.tex.resource_path).ends_with("bridge/hero_shield.webp")
	h.art_root = NO_ART
	assert_bool(h.load_art()).is_false()
	assert_object(h.tex).is_null()

func test_span_plank_follows_the_phase_and_vanishes_when_gone() -> void:
	var sp: CrumbleSpan = auto_free(CrumbleSpan.new())
	assert_bool(sp.load_art()).is_true()
	for ph: String in ["whole", "crack", "fall"]:
		sp.phase = ph
		assert_str(sp.phase_tex().resource_path).ends_with("span_%s.webp" % ph)
	sp.phase = "gone"
	assert_object(sp.phase_tex()).is_null()
	sp.art_root = NO_ART
	sp.phase = "whole"
	assert_bool(sp.load_art()).is_false()
	assert_object(sp.phase_tex()).is_null()

func test_vent_frame_follows_idle_warn_and_burn() -> void:
	var v: FireVent = auto_free(FireVent.new())
	assert_bool(v.load_art()).is_true()
	var lv: Dictionary = Tune.data.get("level", {})
	var cycle := float(lv.get("vent_cycle", 3.0))
	var burn := float(lv.get("vent_burn", 0.8))
	v.t = 0.1
	assert_str(v.phase()).is_equal("idle")
	assert_str(v.current_tex().resource_path).ends_with("vent_warn_1.webp")
	v.t = cycle - burn - 0.05
	assert_str(v.phase()).is_equal("warn")
	assert_str(v.current_tex().resource_path).contains("vent_warn_")
	v.t = cycle - 0.05
	assert_str(v.phase()).is_equal("burn")
	assert_str(v.current_tex().resource_path).ends_with("vent_burn_4.webp")
	v.art_root = NO_ART
	assert_bool(v.load_art()).is_false()
	assert_object(v.current_tex()).is_null()

func test_vent_burn_frame_rises_holds_and_fades() -> void:
	assert_int(FireVent.burn_frame(0.0)).is_equal(0)
	assert_int(FireVent.burn_frame(0.3)).is_equal(1)
	assert_int(FireVent.burn_frame(0.6)).is_equal(2)
	assert_int(FireVent.burn_frame(1.0)).is_equal(3)
	assert_int(FireVent.burn_frame(-1.0)).is_equal(0)

func test_fire_river_animates_its_strip_or_falls_back() -> void:
	var f: SmorodinaFire = auto_free(SmorodinaFire.new())
	assert_bool(f.load_art()).is_true()
	assert_int(f.tex.size()).is_equal(SmorodinaFire.ART_FRAMES)
	f._t = 0.0
	var a := f.current_tex()
	f._t = 1.0 / SmorodinaFire.ART_FPS + 0.001
	assert_object(f.current_tex()).is_not_same(a)
	f.art_root = NO_ART
	assert_bool(f.load_art()).is_false()
	assert_object(f.current_tex()).is_null()

func test_oak_steps_take_their_art_or_fall_back() -> void:
	var want := {"chest": 2, "hare": 6, "duck": 6, "egg": 1}
	for m: String in want:
		var p: OakPiece = auto_free(OakPiece.new())
		p.mode = m
		assert_bool(p.load_art()).override_failure_message(m).is_true()
		assert_int(p.tex.size()).override_failure_message(m).is_equal(int(want[m]))
		p.art_root = NO_ART
		assert_bool(p.load_art()).override_failure_message(m).is_false()
		assert_bool(p.tex.is_empty()).is_true()

func test_oak_fits_under_the_room_ceiling() -> void:
	var room := Rect2(0, 720, 1280, 360)
	assert_float(OakPiece.fit_scale(328.0, 1080.0, room)).is_equal(1.0)
	assert_float(OakPiece.fit_scale(328.0, 960.0, room)).is_equal_approx((960.0 - 720.0 - 8.0) / 328.0, 0.0001)
	assert_float(OakPiece.fit_scale(328.0, 760.0, room)).is_equal(0.5)

func test_oak_chest_hit_box_reaches_the_painted_chest() -> void:
	var p: OakPiece = auto_free(OakPiece.new())
	p.mode = "chest"
	p.room_rect = Rect2(0, 0, 1280, 720)
	p.position = Vector2(100, 700)
	p.load_art()
	assert_float(p.chest_lift()).is_greater(60.0)
	p.art_root = NO_ART
	p.load_art()
	assert_float(p.chest_lift()).is_equal(30.0)

func test_oak_icons_are_the_painted_ones() -> void:
	assert_object(PieceArt.tex(Minimap.OAK_ICON)).is_not_null()
	var door := GodGlyph.icon("door", "oak")
	assert_object(door).is_not_null()
	assert_str(door.resource_path).ends_with("ui_icon_door_oak.webp")
	# the SVG stays as the fallback (and for icon_files_test)
	assert_bool(ResourceLoader.exists(GodGlyph.icon_path("door", "oak"))).is_true()
