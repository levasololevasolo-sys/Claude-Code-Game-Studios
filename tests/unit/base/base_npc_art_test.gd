## Drawn Застава NPCs (design/narrative/characters.md §2-3): the registry lists
## every NPC station with idle/talk/react, every speaker has a painted
## portrait (assets/art/portraits, NPC portraits thread 2026-11-30), and Офеня's lоток
## appears only after the first boss win (characters.md 3.3).
extends GdUnitTestSuite

const NPCS: Array[String] = ["dolya", "potap", "sova", "bayun", "chur", "ofenya"]

func test_registry_has_every_npc_with_three_anims_and_portrait() -> void:
	var reg := NpcSprite.registry()
	assert_float(float(reg.get("px_per_world", 0.0))).is_equal(2.0)
	for id in NPCS:
		var row: Dictionary = (reg.npcs as Dictionary).get(id, {})
		assert_bool(row.is_empty()).override_failure_message("no art for " + id).is_false()
		for a in ["idle", "talk", "react"]:
			assert_bool((row.anims as Dictionary).has(a)).override_failure_message(id + " lacks " + a).is_true()
		assert_bool(bool(row.anims.idle.loop)).is_true()
		assert_bool(bool(row.anims.react.loop)).is_false()
		assert_bool(ResourceLoader.exists(NpcPortrait.custom_path(id))).override_failure_message(id + " has no painted portrait").is_true()
		assert_float(NpcSprite.height_of(id)).is_greater(40.0)

func test_every_scene_speaker_has_a_painted_portrait() -> void:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/navi_scenes.json"))
	for id: String in ((d as Dictionary).get("names", {}) as Dictionary):
		if id == "voice":  # the narrator's voice has no face
			continue
		assert_bool(ResourceLoader.exists(NpcPortrait.custom_path(id))).override_failure_message(id + " has no painted portrait").is_true()

func test_every_talking_station_has_art() -> void:
	for row: Dictionary in Tune.table("base").stations:
		if String(row.kind) != "gate":
			assert_bool(NpcSprite.has_art(String(row.id))).override_failure_message(String(row.id)).is_true()

func test_ofenya_needs_a_boss_win() -> void:
	var row := { "id": "ofenya", "needs": "boss" }
	var m := MetaState.new()
	assert_bool(Base.station_open(row, m)).is_false()
	m.bosses = { "kikimora": 1 }
	assert_bool(Base.station_open(row, m)).is_true()
	assert_bool(Base.station_open({ "id": "potap" }, MetaState.new())).is_true()

## Н4: Пророк plays the painted frames (prorok_frames.py), every sheet one cell
## per frame on the registry grid, the figure as tall as height_world says.
func test_prorok_plays_painted_frames_on_the_registry_grid() -> void:
	var row: Dictionary = (NpcSprite.registry().npcs as Dictionary).get("prorok", {})
	assert_bool(row.is_empty()).is_false()
	var frames := { "idle": 16, "talk": 8, "react": 10 }
	for a: String in frames:
		var m: Dictionary = row.anims[a]
		assert_int(int(m.frames)).override_failure_message(a).is_equal(int(frames[a]))
		assert_int(int(m.cols) * int(m.rows)).is_greater_equal(int(m.frames))
		var tex: Texture2D = load(NpcSprite.ROOT + String(m.sheet))
		assert_object(tex).override_failure_message(a).is_not_null()
		assert_int(tex.get_width()).override_failure_message(a).is_equal(int(row.cell[0]) * int(m.cols))
		assert_int(tex.get_height()).override_failure_message(a).is_equal(int(row.cell[1]) * int(m.rows))
	# the staff and lantern fit: the origin sits inside the cell with the feet above its floor
	assert_float(float(row.origin[0])).is_between(0.0, float(row.cell[0]))
	assert_float(float(row.origin[1])).is_less(float(row.cell[1]))
	assert_float(NpcSprite.height_of("prorok")).is_greater(40.0)
