## Т-6: the background level build. The request key decides whether a prebuilt
## level may be used, and LevelGen.build must give the same level on a worker
## thread as in place (it is pure).
extends GdUnitTestSuite

func _prm(seed_value: int, elites: bool) -> Dictionary:
	return { "seed": seed_value, "tier": 1, "lib_id": "swamp", "lt": { "gen_attempts": 50 },
		"opts": { "knight": true, "secret_ok": false, "elites_ok": elites } }

func test_equal_requests_share_a_key() -> void:
	assert_int(RunDirector.level_key(_prm(5, false))).is_equal(RunDirector.level_key(_prm(5, false)))

func test_a_changed_seed_or_option_changes_the_key() -> void:
	assert_bool(RunDirector.level_key(_prm(5, false)) == RunDirector.level_key(_prm(6, false))).is_false()
	assert_bool(RunDirector.level_key(_prm(5, false)) == RunDirector.level_key(_prm(5, true))).is_false()

func test_worker_thread_builds_the_same_level_as_in_place() -> void:
	var lib := LevelGen.library("swamp")
	var t := LevelGen.tuning_for(Tune.data)
	var seed_value := LevelGen.level_seed(12345, 1)
	var here := LevelGen.build(seed_value, 1, lib, t, {})
	var holder: Array = [{}]
	var task := WorkerThreadPool.add_task(func() -> void: holder[0] = LevelGen.build(seed_value, 1, lib, t, {}))
	WorkerThreadPool.wait_for_task_completion(task)
	assert_int(hash(holder[0])).is_equal(hash(here))
	assert_int((holder[0].rooms as Array).size()).is_equal((here.rooms as Array).size())

# EP-02 (r4 package 47): the knight's tier lives in RunState, so a new run in
# the same session starts with no knight stood, and an old save reads -1.
func test_key_does_not_depend_on_the_previous_run() -> void:
	var d: RunDirector = auto_free(RunDirector.new())
	var old := RunState.new()
	d.run = old
	d.knight_tier = 1  # the knight stood on tier 1 in the ending run
	assert_int(old.knight_tier).is_equal(1)
	d.run = RunState.new()  # the next run of the same session
	assert_int(d.knight_tier).is_equal(-1)
	d.run = null  # summary / base: no run
	assert_int(d.knight_tier).is_equal(-1)

func test_knight_tier_survives_save_and_old_save_reads_minus_one() -> void:
	var r := RunState.new()
	r.knight_tier = 2
	assert_int(RunState.from_dict(r.to_dict()).knight_tier).is_equal(2)
	var old := r.to_dict()
	old.erase("knight_tier")
	assert_int(RunState.from_dict(old).knight_tier).is_equal(-1)

# Bug 2026-12-01 (the game closed at the Пряха): the next run's level was built
# on a worker thread while the base read and first-loaded Tune tables on the
# main thread; LevelGen.build itself called Tune.table("loot") and
# Tune.table("locations"), so two threads changed and read one Dictionary.
# A level request (LevelGen.with_tables) now carries what build needs: a build
# on a worker must not call Tune at all.
func test_worker_build_of_a_level_request_reads_no_tune_table() -> void:
	# Arrange: a request as RunDirector.level_params makes it, tier 2 (Тёмный бор)
	var t := LevelGen.tuning_for(Tune.data)
	t["land"] = "forest"
	t = LevelGen.with_tables(LevelGen.with_encounters(t, Tune.table("encounters")), 2)
	var lib := LevelGen.library("forest")
	var seed_value := LevelGen.level_seed(808688524, 2)
	var before: int = Tune.off_main_calls
	var holder: Array = [{}]
	# Act
	var task := WorkerThreadPool.add_task(func() -> void: holder[0] = LevelGen.build(seed_value, 2, lib, t, { "knight": true, "secret_ok": true, "elites_ok": true }))
	WorkerThreadPool.wait_for_task_completion(task)
	# Assert
	assert_int(Tune.off_main_calls - before).override_failure_message("LevelGen.build read Tune on the worker thread").is_equal(0)
	assert_int((holder[0].rooms as Array).size()).is_greater(0)
	assert_int((holder[0].chests as Array).size()).is_greater(0)

func test_with_tables_gives_the_same_level_as_reading_tune() -> void:
	var t := LevelGen.tuning_for(Tune.data)
	t["land"] = "forest"
	t = LevelGen.with_encounters(t, Tune.table("encounters"))
	var lib := LevelGen.library("forest")
	var seed_value := LevelGen.level_seed(4242, 2)
	var plain := LevelGen.build(seed_value, 2, lib, t, {})
	var carried := LevelGen.build(seed_value, 2, lib, LevelGen.with_tables(t, 2), {})
	assert_str(JSON.stringify(carried.chests)).is_equal(JSON.stringify(plain.chests))
	assert_str(JSON.stringify(carried.get("encounters", []))).is_equal(JSON.stringify(plain.get("encounters", [])))

# Tune.table may be called from two threads at once (the lock): a worker
# hammering the cache while the main thread drops and refills it gives every
# caller a whole table.
func test_table_cache_survives_two_threads() -> void:
	var names := ["loot", "locations", "enemies", "kudel", "base", "bosses"]
	var bad: Array = [0]
	var task := WorkerThreadPool.add_task(func() -> void:
		for i in 400:
			if Tune.table(names[i % names.size()]).is_empty():
				bad[0] += 1)
	for i in 400:
		if i % 50 == 0:
			Tune._lock.lock()
			Tune._tables.clear()
			Tune._lock.unlock()
		Tune.table(names[(i * 7) % names.size()])
	WorkerThreadPool.wait_for_task_completion(task)
	assert_int(int(bad[0])).is_equal(0)
