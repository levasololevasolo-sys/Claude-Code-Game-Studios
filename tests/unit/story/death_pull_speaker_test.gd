## ТЗ N-7 (death lines for every killer of locations 1-5 and the Хозяева
## мест) and N-3 (the death line has its speaker: name and portrait place).
extends GdUnitTestSuite

func test_every_roster_kind_of_locations_1_to_5_has_a_killer_line() -> void:
	var dlg := Tune.table("dialogue")
	var locs := Tune.table("locations")
	for t: String in ["1", "2", "3", "4", "5"]:
		var loc := String(dlg.locations[t])
		for kind: Variant in (locs[t] as Dictionary).get("roster", []):
			var l := StoryRules.death_pull_line(dlg.death_pull_lines, loc, String(kind), 0)
			assert_str(String(l.get("killer", ""))).override_failure_message("no killer line for %s" % kind).is_equal(String(kind))

func test_kingdom_roster_and_mini_bosses_have_two_lines() -> void:
	var pool: Array = Tune.table("dialogue").death_pull_lines
	var ids: Array[String] = ["bone_warrior", "kostnik", "bone_archer", "vran", "kladovik", "statue"]
	var mb := Tune.table(MiniBossRules.TABLE)
	for t in range(1, 6):
		ids.append(MiniBossRules.id_for_tier(mb, t))
	for k: String in ids:
		var n := pool.filter(func(l: Dictionary) -> bool: return String(l.get("killer", "")) == k).size()
		assert_int(n).override_failure_message(k).is_greater_equal(2)

func test_every_death_line_has_a_named_speaker() -> void:
	var dlg := Tune.table("dialogue")
	for l: Dictionary in dlg.death_pull_lines:
		assert_str(String((dlg.names as Dictionary).get(String(l.get("npc", "")), ""))).is_equal("Пряха")

func test_face_sits_left_of_the_text_and_on_screen() -> void:
	assert_float(DeathPull.face_x(800.0)).is_equal_approx(960.0 - 400.0 - 24.0 - 96.0, 0.01)
	assert_float(DeathPull.face_x(1900.0)).is_equal(16.0)

func test_showing_counts_live_pulls() -> void:
	assert_bool(DeathPull.showing()).is_false()
	var dp: DeathPull = auto_free(DeathPull.new())
	add_child(dp)
	assert_bool(DeathPull.showing()).is_true()
	remove_child(dp)
	assert_bool(DeathPull.showing()).is_false()
