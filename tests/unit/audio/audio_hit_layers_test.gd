## ТЗ-SN-03: a hero hit is a body by the target's material plus a weight by the
## weapon; a combo finisher's weight is hit_heavy; every id has its files.
extends GdUnitTestSuite

const AudioScript := preload("res://src/core/audio.gd")

func _cfg() -> Dictionary:
	return AudioScript.load_config(AudioScript.CONFIG_PATH)

func test_material_picks_the_body() -> void:
	var cfg := _cfg()
	assert_array(AudioScript.hit_ids(cfg, "metal", "heavy", false)).is_equal([&"hit_metal", &"hit_weight_heavy"])
	assert_array(AudioScript.hit_ids(cfg, "wood", "mid", false)).is_equal([&"hit_wood", &"hit_weight_mid"])
	assert_array(AudioScript.hit_ids(cfg, "undead", "light", false)).is_equal([&"hit_bone"])
	assert_array(AudioScript.hit_ids(cfg, "ice", "mid", false)).is_equal([&"hit_ice", &"hit_weight_mid"])

func test_flesh_and_unknown_keep_the_old_hit() -> void:
	var cfg := _cfg()
	assert_array(AudioScript.hit_ids(cfg, "flesh", "light", false)).is_equal([&"hit"])
	assert_array(AudioScript.hit_ids(cfg, "", "light", false)).is_equal([&"hit"])

func test_finisher_weight_is_hit_heavy() -> void:
	var cfg := _cfg()
	assert_array(AudioScript.hit_ids(cfg, "metal", "light", true)).is_equal([&"hit_metal", &"hit_heavy"])

func test_weight_class_by_family() -> void:
	var cfg := _cfg()
	assert_str(AudioScript.weight_of(cfg, "hammer")).is_equal("heavy")
	assert_str(AudioScript.weight_of(cfg, "sickles")).is_equal("light")
	assert_str(AudioScript.weight_of(cfg, "")).is_equal("mid")

func test_every_material_of_the_bestiary_has_a_body() -> void:
	var cfg := _cfg()
	var t: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/enemies.json"))
	for id: String in t:
		if t[id] is Dictionary and (t[id] as Dictionary).has("material"):
			assert_str(AudioScript.lookup(cfg, "hit_material", String(t[id].material))).override_failure_message(id).is_not_empty()

func test_layer_files_exist() -> void:
	var cfg := _cfg()
	for table: String in ["hit_material", "hit_weight"]:
		for k: String in cfg[table]:
			var id := String(cfg[table][k])
			for f: Variant in cfg.sounds[id].files:
				assert_bool(FileAccess.file_exists(AudioScript.file_path(String(f)))).override_failure_message(String(f)).is_true()
