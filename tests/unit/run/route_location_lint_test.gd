## The location of a tier comes from the run's route (RunRoute.row / key),
## never from locations.json[str(tier)]: on a swapped route that showed the
## frost hut and chest in the forest (location bugs 2026-12-08, bug 3).
extends GdUnitTestSuite

const DIRS: Array[String] = ["res://src/world", "res://src/run", "res://src/enemies", "res://src/loot"]
const BAD: Array[String] = ['table("locations").get(str(tier)', 'table("locations").get(str(world.tier)', 'table("locations").get(str(run.tier)']

func _scripts(dir: String, out: Array[String]) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_scripts(dir.path_join(d), out)

func test_no_script_reads_the_location_row_by_tier() -> void:
	# Arrange
	var files: Array[String] = []
	for d in DIRS:
		_scripts(d, files)
	# Act
	var hits: Array[String] = []
	for f in files:
		var src := FileAccess.get_file_as_string(f)
		for b in BAD:
			if src.contains(b):
				hits.append("%s: %s" % [f, b])
	# Assert
	assert_array(hits).is_empty()

func test_route_row_follows_a_swapped_route() -> void:
	RunRoute.active = ["1", "3", "2", "4", "5"]
	var lib := String(RunRoute.row(2).get("lib", ""))
	RunRoute.active = []
	assert_str(lib).is_equal(String((Tune.table("locations").get("3", {}) as Dictionary).get("lib", "")))
