## «Нить дня» (ТЗ GD-09; src/run/daily_rules.gd): the seed is the date, the
## menu item opens after 3 runs on a slot without a waiting run, two starts on
## one date give the same Доли, start weapon, forks and rune offers, and the
## day's best (tier, time, kills) is kept locally and only beaten by a better run.
extends GdUnitTestSuite

const DAY: Dictionary = { "year": 2026, "month": 11, "day": 29 }

static func _json(n: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/%s.json" % n))

func test_seed_is_the_date_yyyymmdd() -> void:
	assert_int(DailyRules.seed_of(DAY)).is_equal(20261129)
	assert_str(DailyRules.date_text(20261129)).is_equal("29.11.2026")
	assert_int(DailyRules.seed_of({ "year": 2027, "month": 1, "day": 2 })).is_equal(20270102)

func test_menu_item_opens_after_three_runs_without_a_waiting_run() -> void:
	var flow := _json("unlock_flow")
	assert_int(DailyRules.unlock_run(flow)).is_equal(3)
	assert_bool(DailyRules.offered({ "runs": 2 }, flow)).is_false()
	assert_bool(DailyRules.offered({ "runs": 3 }, flow)).is_true()
	assert_bool(DailyRules.offered({ "runs": 7, "run_on": true }, flow)).is_false()
	assert_bool(DailyRules.offered({}, flow)).is_false()
	assert_bool(DailyRules.offered({ "runs": 9, "broken": true }, flow)).is_false()

## One «start» of the day's run, as RunDirector does it: the run's RunRng,
## the Доли, the weapon, the levels of the first two locations and the first
## rune offers with their rarities.
static func _start(day_seed: int) -> Dictionary:
	var tune := _json("tuning")
	var rng := RunRng.new(day_seed)
	var fates := FateRules.deal(rng.stream("boons"), _json("fates"))
	var forks: Array = []
	var enc := EncounterRunner.for_runs(_json("encounters"), int(DailyRules.unlock_args(tune).x))
	var locs := _json("locations")
	for tier in [1, 2]:
		var lib := LevelGen.library(String((locs[str(tier)] as Dictionary).get("lib", "swamp")))
		var t := LevelGen.with_encounters(LevelGen.with_seals(LevelGen.tuning_for(tune), _json("artifacts"), tier), enc)
		var lv := LevelGen.build(LevelGen.level_seed(day_seed, tier), tier, lib, t, { "elites_ok": true })
		forks.append(str(lv.forks))
		forks.append(str(lv.encounters))
	var b := RunBuild.make()
	var offers: Array = []
	var tbl := _json("rune_rarity")
	for god: String in ["perun", "veles", "kupala"]:
		var ids := RuneOffer.build_offer(god, b, rng.stream("boons"), tune, 3)
		offers.append([ids, RuneRarity.roll_offer(ids, b.slot_of, rng.stream("boons"), 2, tbl)])
	return { "fates": fates, "weapon": DailyRules.weapon(day_seed, tune), "forks": forks, "offers": str(offers) }

func test_two_starts_on_one_date_give_the_same_forks_and_rune_offers() -> void:
	var d := DailyRules.seed_of(DAY)
	var a := _start(d)
	var b := _start(d)
	assert_array(a.fates).is_equal(b.fates)
	assert_int((a.fates as Array).size()).is_equal(3)
	assert_str(String(a.weapon)).is_equal(String(b.weapon))
	assert_bool(Weapon.make(String(a.weapon)) != null).is_true()
	assert_array(a.forks).is_equal(b.forks)
	assert_str(String(a.offers)).is_equal(String(b.offers))
	# Another day plays another thread.
	var c := _start(d + 1)
	assert_bool(str(c.forks) != str(a.forks) or str(c.offers) != str(a.offers)).is_true()

func test_unlocks_are_fixed_for_every_save() -> void:
	var tune := _json("tuning")
	var ua := DailyRules.unlock_args(tune)
	var gods: Array[String] = ["perun", "veles"]
	assert_dict(DoorRules.unlocks(ua.x, ua.y, gods, tune)).is_equal(DoorRules.unlocks(ua.x, ua.y, gods, tune))
	assert_int(ua.x).is_greater_equal(int(tune.get("unlock_all_gods_runs", 1)))

func test_best_result_is_kept_and_only_beaten_by_a_better_run() -> void:
	var t := _json("tuning")
	var extra := {}
	var d := 20261129
	assert_bool(DailyRules.record(extra, d, { "tier": 2, "time": 600.0, "kills": 80 }, t)).is_true()
	assert_bool(DailyRules.record(extra, d, { "tier": 2, "time": 500.0, "kills": 70 }, t)).is_false()
	assert_bool(DailyRules.record(extra, d, { "tier": 2, "time": 550.0, "kills": 80 }, t)).is_true()
	assert_bool(DailyRules.record(extra, d, { "tier": 3, "time": 900.0, "kills": 10 }, t)).is_true()
	assert_int(int(DailyRules.best(extra, d).tier)).is_equal(3)
	assert_dict(DailyRules.best(extra, d + 1)).is_empty()
	# It survives the save (MetaState.extra) and holds only keep_days days.
	var m := MetaState.new()
	m.extra = extra
	var back := MetaState.from_dict(JSON.parse_string(JSON.stringify(m.to_dict())))
	assert_int(int(DailyRules.best(back.extra, d).kills)).is_equal(10)
	for i in 40:
		DailyRules.record(extra, 20260101 + i, { "tier": 1, "time": 1.0, "kills": 1 }, t)
	assert_int((extra.daily as Dictionary).size()).is_equal(int(DailyRules.cfg(t).keep_days))

func test_result_of_reads_tier_time_and_kills() -> void:
	var r := RunState.new()
	r.tier = 4
	r.kills = 123
	r.time = 754.26
	assert_dict(DailyRules.result_of(r.to_dict())).is_equal({ "tier": 4, "time": 754.3, "kills": 123 })
	assert_str(DailyScreen.result_line({ "tier": 4, "time": 754.3, "kills": 123 })).is_equal("Ярус 4 · 12:34 · убийств 123")
