## TD-01: tests/integration/checks.json is the single list of scenario checks.
extends GdUnitTestSuite

const PATH := "res://tests/integration/checks.json"

func _man() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(PATH)) as Dictionary

func _checks() -> Dictionary:
	return _man()["checks"] as Dictionary

func test_every_entry_has_flag_and_positive_timeout() -> void:
	var defaults: Dictionary = _man()["defaults"]
	assert_int(int(defaults["timeout_s"])).is_equal(300)
	assert_int(int(defaults["watchdog_margin_s"])).is_equal(10)
	for n: String in _checks().keys():
		var e: Dictionary = _checks()[n]
		assert_str(String(e.get("flag", ""))).override_failure_message("%s: no flag" % n).is_not_empty()
		assert_float(float(e.get("timeout_s", defaults["timeout_s"]))).override_failure_message("%s: timeout_s" % n).is_greater(0.0)

func test_menu_uses_the_real_slots() -> void:
	assert_str(String(_checks()["menu"]["save_mode"])).is_equal("slots")

func test_navi_checks_carry_their_turn() -> void:
	for n: String in ["navi", "navi-late"]:
		var has := false
		for a: String in _checks()[n]["args"]:
			has = has or a.begins_with("--navi=")
		assert_bool(has).override_failure_message("%s: no --navi=" % n).is_true()

func test_long_checks_have_their_own_timeout() -> void:
	assert_int(int(_checks()["settings"]["timeout_s"])).is_equal(600)
	assert_int(int(_checks()["finale"]["timeout_s"])).is_equal(600)

func test_weapons_and_all_bosses_are_listed() -> void:
	assert_array(_checks()["weapons"]["args"]).contains(["--room=1"])
	for id: String in ["kikimora", "likho", "morena", "gorynych", "koschei", "yaga"]:
		assert_bool(_checks().has("boss-" + id)).override_failure_message("boss-" + id).is_true()

func test_perf_is_headless_short() -> void:
	assert_str(String(_checks()["perf"]["renderer"])).is_equal("headless")
	assert_array(_checks()["perf"]["args"]).contains(["--perf-short"])

func test_selftest_is_not_in_the_default_run_and_every_est_is_positive() -> void:
	assert_bool(bool(_checks()["selftest-error"].get("selftest", false))).is_true()
	for n: String in _checks().keys():
		assert_float(float(_checks()[n].get("est_s", 120))).is_greater(0.0)

func test_world_flags_are_all_in_the_manifest() -> void:
	# the same comparison as `run_checks.sh --list-missing`
	var out: Array = []
	var code := OS.execute("python3", ["tools/ci/checks_manifest.py", "missing"], out)
	assert_int(code).override_failure_message("list-missing: %s" % str(out)).is_equal(0)
