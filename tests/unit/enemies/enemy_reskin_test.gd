## Reskins (locations 4-5): a row with "base" takes the base row's fields it
## does not set, and EnemyRoster.make runs the base script under the new id.
extends GdUnitTestSuite

const TuneScript := preload("res://src/core/tune.gd")

func test_resolve_bases_fills_missing_fields_from_base() -> void:
	# Arrange
	var t := { "a": { "hp": 3, "w": 1 }, "b": { "base": "a", "hp": 5 } }
	# Act
	var r := TuneScript.resolve_bases(t)
	# Assert
	assert_int(int(r.b.hp)).is_equal(5)
	assert_int(int(r.b.w)).is_equal(1)
	assert_str(String(r.b.base)).is_equal("a")

func test_resolve_bases_unknown_base_leaves_row() -> void:
	var r := TuneScript.resolve_bases({ "b": { "base": "nope", "hp": 5 } })
	assert_bool((r.b as Dictionary).has("w")).is_false()

func test_base_of_reskin_and_plain_kind() -> void:
	var t := { "crawler": { "hp": 1 }, "polkan": { "base": "crawler" } }
	assert_str(EnemyRoster.base_of("polkan", t)).is_equal("crawler")
	assert_str(EnemyRoster.base_of("crawler", t)).is_equal("crawler")

func test_make_reskin_keeps_its_id_and_stats_after_setup() -> void:
	# Arrange
	var e: Enemy = auto_free(EnemyRoster.make("polkan"))
	# Act
	e.setup()
	# Assert: crawler rules, Полкан's id and name
	assert_object(e).is_instanceof(load("res://src/enemies/crawler.gd"))
	assert_str(e.kind_id).is_equal("polkan")
	assert_str(String(e.stats.get("name", ""))).is_equal("Полкан")
	assert_float(float(e.stats.get("charge", 0.0))).is_greater(0.0)

func test_every_location_4_5_kind_has_a_script_and_drawn_art() -> void:
	var locs: Dictionary = Tune.table("locations")
	for tier in ["4", "5"]:
		for kind: String in (locs[tier] as Dictionary).roster:
			assert_bool(EnemyRoster.KINDS.has(EnemyRoster.base_of(kind, Tune.table("enemies")))).override_failure_message(kind).is_true()
			assert_bool(DrawnEnemyVisual.has_kind(kind)).override_failure_message(kind).is_true()
