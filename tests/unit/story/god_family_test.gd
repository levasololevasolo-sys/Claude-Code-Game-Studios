## «Боги как семья с распрями» (redesign-plan Н-6): rival_taken, refused_n,
## union_with and Мокошь's nedolya lines over a god's offer (StoryRules).
extends GdUnitTestSuite

const BANK := [
	{ "id": "p1", "god": "perun", "ru": "plain" },
	{ "id": "p_rv", "god": "perun", "kind": "rival_taken", "rival": ["veles"], "ru": "rival" },
	{ "id": "p_r2", "god": "perun", "kind": "refused_n", "n": 2, "ru": "r2" },
	{ "id": "p_r5", "god": "perun", "kind": "refused_n", "n": 5, "ru": "r5" },
	{ "id": "s_u", "god": "stribog", "kind": "union_with", "with": "perun", "ru": "union" },
	{ "id": "s1", "god": "stribog", "ru": "s plain" },
	{ "id": "m_n", "god": "mokosh", "kind": "nedolya", "ru": "nedolya" },
	{ "id": "m_f", "god": "mokosh", "kind": "rival_taken", "rival": ["perun", "veles"], "rival_all": true, "ru": "feud" },
]

func _ctx(over: Dictionary = {}) -> Dictionary:
	var c := { "held": [], "union": "", "refused": 0, "curse": false, "said": {}, "recent": [], "roll": 0.0, "chance": 0.6 }
	c.merge(over, true)
	return c

func test_rival_line_when_the_rival_is_held() -> void:
	assert_str(String(StoryRules.family_line(BANK, "perun", _ctx({ "held": ["veles"] })).get("id", ""))).is_equal("p_rv")
	assert_bool(StoryRules.family_line(BANK, "perun", _ctx({ "held": ["zhiva"] })).is_empty()).is_true()

func test_rival_line_waits_for_the_roll() -> void:
	assert_bool(StoryRules.family_line(BANK, "perun", _ctx({ "held": ["veles"], "roll": 0.9 })).is_empty()).is_true()

func test_mokosh_feud_needs_both_rivals() -> void:
	assert_bool(StoryRules.family_line(BANK, "mokosh", _ctx({ "held": ["perun"] })).is_empty()).is_true()
	assert_str(String(StoryRules.family_line(BANK, "mokosh", _ctx({ "held": ["perun", "veles"] })).id)).is_equal("m_f")

func test_mokosh_speaks_for_nedolya_under_the_curse() -> void:
	assert_str(String(StoryRules.family_line(BANK, "mokosh", _ctx({ "curse": true })).id)).is_equal("m_n")

func test_refused_takes_the_largest_unsaid_n() -> void:
	assert_str(String(StoryRules.family_line(BANK, "perun", _ctx({ "refused": 6 })).id)).is_equal("p_r5")
	assert_str(String(StoryRules.family_line(BANK, "perun", _ctx({ "refused": 6, "said": { "god:p_r5": true } })).id)).is_equal("p_r2")
	assert_bool(StoryRules.family_line(BANK, "perun", _ctx({ "refused": 1 })).is_empty()).is_true()

func test_union_partner_answers_without_a_roll() -> void:
	assert_str(String(StoryRules.family_line(BANK, "perun", _ctx({ "union": "stribog", "roll": 0.99 })).id)).is_equal("s_u")

func test_plain_pool_skips_family_lines() -> void:
	for r in [0.0, 0.3, 0.6, 0.99]:
		var l := StoryRules.god_line(BANK, "perun", { "seen": 3, "roll": r })
		assert_str(String(l.id)).is_equal("p1")

func test_note_god_pick_counts_refusals() -> void:
	var meta := MetaState.new()
	assert_int(StoryRules.note_god_pick(meta, "perun", "rod", "passive")).is_equal(1)
	assert_int(StoryRules.note_god_pick(meta, "perun", "perun", "strike")).is_equal(1)
	assert_int(StoryRules.note_god_pick(meta, "perun", "", "duo")).is_equal(1)
	assert_int(StoryRules.note_god_pick(meta, "perun", "", "rest")).is_equal(2)
	assert_int(StoryRules.note_god_pick(meta, "rod", "kupala", "strike")).is_equal(0)

func test_refused_lines_are_once_per_save() -> void:
	var meta := MetaState.new()
	StoryRules.note_family_line(meta, { "id": "p_r2", "kind": "refused_n" })
	StoryRules.note_family_line(meta, { "id": "p_rv", "kind": "rival_taken" })
	assert_bool(meta.story.said.has("god:p_r2")).is_true()
	assert_bool(meta.story.said.has("god:p_rv")).is_false()

func test_shipped_bank_has_the_three_feuds() -> void:
	var bank: Array = Tune.table("dialogue").get("god_lines", [])
	var c := _ctx({ "roll": 0.0 })
	c.held = ["veles"]
	assert_bool(StoryRules.family_line(bank, "perun", c).is_empty()).is_false()
	c.held = ["chernobog"]
	assert_bool(StoryRules.family_line(bank, "zhiva", c).is_empty()).is_false()
	assert_bool(StoryRules.family_line(bank, "mokosh", _ctx({ "curse": true })).is_empty()).is_false()
