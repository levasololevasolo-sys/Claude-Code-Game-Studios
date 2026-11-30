## Challenge chests (design/gdd/loot-and-chests.md §3.6): pick, trial size, verdict.
extends GdUnitTestSuite

const CFG := {
	"chance_by_tier": { "1": 1.0, "2": 1.0, "3": 1.0, "4": 1.0, "5": 1.0 },
	"kind_w": { "guard": 60, "trial": 40 },
	"trial_n_by_tier": { "1": 10, "2": 12, "3": 15, "4": 18, "5": 20 },
	"trial_n_navi_per2": 1, "trial_n_cap": 5,
}

func _rooms() -> Array:
	return [{ "kind": "entry" }, { "kind": "battle" }, { "kind": "nook" }]

func _chests() -> Array:
	return [{ "room": 0 }, { "room": 1 }, { "room": 2 }, { "room": 1, "rich": true }, { "room": 1, "vault": true }]

func test_pick_only_ordinary_chest_outside_nook_and_entry() -> void:
	for s in 40:
		var got := ChallengeChest.pick(_chests(), _rooms(), s, 3, 0, false, CFG)
		assert_int(int(got.i)).is_equal(1)

func test_pick_first_run_guard_only() -> void:
	for s in 40:
		assert_str(String(ChallengeChest.pick(_chests(), _rooms(), s, 3, 0, true, CFG).kind)).is_equal("guard")

func test_pick_both_kinds_appear_over_seeds() -> void:
	var kinds := {}
	for s in 60:
		kinds[String(ChallengeChest.pick(_chests(), _rooms(), s, 3, 0, false, CFG).kind)] = true
	assert_bool(kinds.has("guard") and kinds.has("trial")).is_true()

func test_pick_zero_chance_none() -> void:
	var cfg := CFG.duplicate()
	cfg["chance_by_tier"] = { "3": 0.0 }
	assert_int(int(ChallengeChest.pick(_chests(), _rooms(), 5, 3, 0, false, cfg).i)).is_equal(-1)

func test_pick_same_seed_same_result() -> void:
	assert_dict(ChallengeChest.pick(_chests(), _rooms(), 11, 2, 1, false, CFG)).is_equal(ChallengeChest.pick(_chests(), _rooms(), 11, 2, 1, false, CFG))

func test_trial_need_by_tier_and_navi_capped() -> void:
	assert_int(ChallengeChest.trial_need(1, 0, CFG)).is_equal(10)
	assert_int(ChallengeChest.trial_need(5, 0, CFG)).is_equal(20)
	assert_int(ChallengeChest.trial_need(3, 4, CFG)).is_equal(17)
	assert_int(ChallengeChest.trial_need(5, 30, CFG)).is_equal(25)

func test_trial_broken_only_on_hp_loss() -> void:
	assert_bool(ChallengeChest.trial_broken(100.0, 100.0)).is_false()
	assert_bool(ChallengeChest.trial_broken(100.0, 120.0)).is_false()
	assert_bool(ChallengeChest.trial_broken(100.0, 97.0)).is_true()

func test_pick_prefers_challenge_ok_chests() -> void:
	var ch := _chests()
	ch.append({ "room": 1, "challenge_ok": true })
	for s in 30:
		assert_int(int(ChallengeChest.pick(ch, _rooms(), s, 3, 0, false, CFG).i)).is_equal(5)
