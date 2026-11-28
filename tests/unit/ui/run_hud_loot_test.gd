## RunHud loot line and BuildPage rows (fix-plan P1-11).
extends GdUnitTestSuite

func test_entries_embers_first_then_resources_skipping_zero() -> void:
	# Arrange
	var res := { "gears": 3, "cores": 0 }
	# Act
	var e := RunHud.entries(12, res)
	# Assert
	assert_int(e.size()).is_equal(2)
	assert_str(String(e[0].key)).is_equal("embers")
	assert_int(int(e[0].n)).is_equal(12)
	assert_str(String(e[1].key)).is_equal("gears")

func test_entries_show_bank_and_the_location_resource_at_zero() -> void:
	# Arrange: nothing picked up yet, 340 embers at home, the Swamp yields gears
	var res := {}
	# Act
	var e := RunHud.entries(0, res, 340, "gears")
	# Assert
	assert_int(e.size()).is_equal(2)
	assert_str(String(e[0].note)).is_equal("в запасе 340")
	assert_str(String(e[1].key)).is_equal("gears")
	assert_int(int(e[1].n)).is_equal(0)

func test_loc_res_reads_the_location_table() -> void:
	assert_str(RunHud.loc_res(1)).is_equal(String(Tune.table("locations")["1"].res))

func test_rises_counts_growth_and_a_new_resource_from_zero() -> void:
	# Arrange
	var last := { "embers": 5 }
	var now: Array[Dictionary] = [{ "key": "embers", "n": 9 }, { "key": "gears", "n": 2 }]
	# Act
	var r := RunHud.rises(last, now)
	# Assert
	assert_int(r.size()).is_equal(2)
	assert_int(int(r[0].n)).is_equal(4)
	assert_int(int(r[1].n)).is_equal(2)

func test_rises_nothing_on_the_first_frame() -> void:
	var now: Array[Dictionary] = [{ "key": "embers", "n": 30 }]
	assert_int(RunHud.rises({}, now).size()).is_equal(0)

func test_rises_ignores_a_spend() -> void:
	var now: Array[Dictionary] = [{ "key": "embers", "n": 1 }]
	assert_int(RunHud.rises({ "embers": 5 }, now).size()).is_equal(0)

func test_add_pop_merges_same_key_and_restarts_timer() -> void:
	# Arrange
	var pops: Array[Dictionary] = [{ "key": "embers", "n": 3, "t": 0.9 }]
	# Act
	RunHud.add_pop(pops, "embers", 2)
	RunHud.add_pop(pops, "gears", 1)
	# Assert
	assert_int(pops.size()).is_equal(2)
	assert_int(int(pops[0].n)).is_equal(5)
	assert_float(float(pops[0].t)).is_equal(0.0)

func test_build_rows_list_slots_weapon_state_and_loot() -> void:
	# Arrange
	var b := RunBuild.make()
	b.take("perun_s")
	var r := RunState.new()
	r.embers = 4
	# Act
	var rows := BuildPage.rows(b, null, null, "ring", r)
	var texts: PackedStringArray = []
	for row: Dictionary in rows:
		texts.append(String(row.get("text", "")) + "|" + String(row.get("sub", "")))
	var all := "\n".join(texts)
	# Assert
	assert_str(all).contains("Удар Перуна ●○○")
	assert_str(all).contains("Коло")
	assert_str(all).contains("Угли 4")
	assert_int(rows.filter(func(x: Dictionary) -> bool: return x.get("head", false)).size()).is_equal(3)

func test_every_amulet_has_a_painted_medallion() -> void:
	for id: String in Tune.table("amulets"):
		if id.begins_with("_"):
			continue
		assert_bool(ResourceLoader.exists(AmuletHud.icon_path(id))).override_failure_message(id).is_true()

func test_ui_font_is_present() -> void:
	assert_bool(ResourceLoader.exists(UiFont.PATH)).is_true()

# Review r2 D17: the charge meter has one name whatever amulet is worn.
func test_meter_text_names_the_flare_not_the_amulet() -> void:
	assert_str(AmuletHud.meter_text(20.0)).is_equal("Вспышка 20%")
	assert_str(AmuletHud.meter_text(134.6)).is_equal("Вспышка 135%")
