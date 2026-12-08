## «Кудель Пряхи» (ТЗ-LO-01): each kind counted from a MetaState fixture, the
## claim paid once, fern to embers with the tree full, ash per body, «Нить дня»
## counts only days, the shown list and the summary line.
extends GdUnitTestSuite

func _t() -> Dictionary:
	return {
		"visible_ahead": 2,
		"groups": {
			"hosts": { "name": "Хозяева", "from_runs": 0 },
			"turns": { "name": "Витки", "from_runs": 0, "open": { "wins": 1 } },
			"outpost": { "name": "Застава", "from_runs": 4 },
		},
		"list": [
			{ "id": "kik1", "group": "hosts", "kind": "boss_beaten", "args": { "boss": "kikimora", "n": 1 }, "reward": { "type": "embers", "n": 80 }, "name": "К1" },
			{ "id": "kik3", "group": "hosts", "kind": "boss_beaten", "args": { "boss": "kikimora", "n": 3 }, "reward": { "type": "res", "id": "gears", "n": 20 }, "name": "К3" },
			{ "id": "leshy", "group": "hosts", "kind": "host_beaten", "args": { "host": "leshy" }, "reward": { "type": "rushnik", "id": "r01" }, "name": "Леший" },
			{ "id": "navi2", "group": "turns", "kind": "navi_win", "args": { "n": 2 }, "reward": { "type": "fern", "n": 2 }, "name": "В2" },
			{ "id": "ash_hammer_4", "group": "turns", "kind": "ash_win_body", "args": { "body": "hammer", "ash": 4 }, "reward": { "type": "line", "id": "l1" }, "name": "П4" },
			{ "id": "days1", "group": "outpost", "kind": "daily_days", "args": { "n": 1 }, "reward": { "type": "embers", "n": 100 }, "name": "Д1" },
			{ "id": "armor1", "group": "outpost", "kind": "armor_tier", "args": { "tier": 1 }, "reward": { "type": "embers", "n": 100 }, "name": "Б1" },
			{ "id": "odd", "group": "hosts", "kind": "nope", "args": {}, "reward": { "type": "embers", "n": 1 }, "name": "?" },
		],
		"rushnik": [{ "id": "r01", "name": "Изба", "colors": ["#e8dcc0", "#2b3566", "#b6e36b"] }],
		"lines": { "l1": { "ru": "Слово", "en": "Word" } },
	}

func _meta() -> MetaState:
	var m := MetaState.new()
	m.res = MetaState.defaults().res.duplicate()
	return m

func test_boss_beaten_counts_kills_and_caps_progress() -> void:
	var m := _meta()
	m.bosses["kikimora"] = 2
	var t := _t()
	assert_array(KudelRules.progress(m, KudelRules.task("kik3", t))).is_equal([2, 3])
	m.bosses["kikimora"] = 7
	assert_array(KudelRules.progress(m, KudelRules.task("kik3", t))).is_equal([3, 3])
	assert_array(KudelRules.evaluate(m, t)).contains(["kik1", "kik3"])

func test_host_navi_armor_and_days_count_from_the_save() -> void:
	var m := _meta()
	var t := _t()
	m.hosts = ["leshy"]
	m.story["navi_wins"] = { "3": 1 }
	m.armor = { "head": 1, "torso": 2, "arms": 1, "legs": 1, "cloak": 1 }
	m.extra[DailyRules.EXTRA_KEY] = { "20261130": {} }
	for id in ["leshy", "navi2", "armor1", "days1"]:
		assert_bool(KudelRules.met(m, KudelRules.task(id, t))).is_true()
	m.armor["cloak"] = 0
	assert_bool(KudelRules.met(m, KudelRules.task("armor1", t))).is_false()

func test_unknown_kind_is_never_done() -> void:
	var m := _meta()
	assert_bool(KudelRules.met(m, KudelRules.task("odd", _t()))).is_false()
	assert_bool(KudelRules.evaluate(m, _t()).has("odd")).is_false()

func test_note_win_keeps_the_best_ash_per_body() -> void:
	var m := _meta()
	KudelRules.note_win(m, "hammer", 5)
	KudelRules.note_win(m, "hammer", 3)
	KudelRules.note_win(m, "spear", 0)
	assert_dict(KudelRules.state(m).ash_body as Dictionary).is_equal({ "hammer": 5 })
	assert_bool(KudelRules.met(m, KudelRules.task("ash_hammer_4", _t()))).is_true()

func test_closed_group_task_waits_until_the_group_opens() -> void:
	var m := _meta()
	m.armor = { "head": 1, "torso": 1, "arms": 1, "legs": 1, "cloak": 1 }
	assert_bool(KudelRules.evaluate(m, _t()).has("armor1")).is_false()
	assert_int(KudelRules.pending(m, _t())).is_equal(0)
	m.runs = 4
	assert_bool(KudelRules.evaluate(m, _t()).has("armor1")).is_true()

func test_daily_run_counts_only_daily_days() -> void:
	var m := _meta()
	m.runs = 4
	m.bosses["kikimora"] = 1
	m.extra[DailyRules.EXTRA_KEY] = { "20261130": {} }
	var fresh := KudelRules.evaluate(m, _t(), true)
	assert_array(fresh).is_equal(["days1"])
	assert_array(KudelRules.evaluate(m, _t())).contains(["kik1"])

func test_claim_pays_once() -> void:
	# Arrange
	var m := _meta()
	m.bosses["kikimora"] = 1
	KudelRules.evaluate(m, _t())
	# Act
	var got := KudelRules.claim(m, "kik1", _t())
	var again := KudelRules.claim(m, "kik1", _t())
	# Assert
	assert_int(int(got.n)).is_equal(80)
	assert_bool(again.is_empty()).is_true()
	assert_int(m.embers).is_equal(80)
	assert_int(KudelRules.pending(m, _t())).is_equal(0)

func test_claim_before_done_gives_nothing() -> void:
	var m := _meta()
	assert_bool(KudelRules.claim(m, "kik1", _t()).is_empty()).is_true()
	assert_int(m.embers).is_equal(0)

func test_fern_goes_to_the_tree_or_to_embers_when_full() -> void:
	var m := _meta()
	m.wins = 1
	m.story["navi_wins"] = { "2": 1 }
	KudelRules.evaluate(m, _t())
	var f0 := Legacy.fern(m)
	KudelRules.claim(m, "navi2", _t())
	if Legacy.full(m, Legacy.table()):
		assert_int(m.embers).is_greater(0)
	else:
		assert_int(Legacy.fern(m)).is_equal(f0 + 2)

func test_res_rushnik_and_line_rewards() -> void:
	var m := _meta()
	m.wins = 1
	m.bosses["kikimora"] = 3
	m.hosts = ["leshy"]
	KudelRules.note_win(m, "hammer", 4)
	KudelRules.evaluate(m, _t())
	KudelRules.claim(m, "kik3", _t())
	assert_int(int(m.res.gears)).is_equal(20)
	KudelRules.claim(m, "leshy", _t())
	assert_str(KudelRules.towel_pattern(m)).is_equal("r01")
	assert_int(KudelRules.rushnik_colors("r01", _t()).size()).is_equal(3)
	assert_str(String(KudelRules.claim(m, "ash_hammer_4", _t()).text)).is_equal("Слово")

func test_shown_respects_groups_and_visible_ahead() -> void:
	var m := _meta()
	var ids := KudelRules.shown(m, _t()).map(func(x: Dictionary) -> String: return String(x.id))
	assert_array(ids).is_equal(["kik1", "kik3"])  # turns closed (no win), outpost closed (runs < 4)
	m.bosses["kikimora"] = 1
	KudelRules.evaluate(m, _t())
	KudelRules.claim(m, "kik1", _t())
	ids = KudelRules.shown(m, _t()).map(func(x: Dictionary) -> String: return String(x.id))
	assert_array(ids).is_equal(["kik3", "leshy"])

func test_body_first_puts_the_weapon_steps_ahead() -> void:
	var m := _meta()
	m.wins = 1
	var ids := KudelRules.shown(m, _t(), "hammer").map(func(x: Dictionary) -> String: return String(x.id))
	assert_int(ids.find("ash_hammer_4")).is_less(ids.find("navi2"))

func test_summary_line_names_the_nearest_task() -> void:
	var m := _meta()
	m.bosses["kikimora"] = 2
	KudelRules.evaluate(m, _t())
	KudelRules.claim(m, "kik1", _t())
	assert_str(KudelRules.summary_line(m, _t())).is_equal("Кудель: К3 — 2 / 3")

func test_old_save_without_kudel_gets_defaults() -> void:
	var m := MetaState.from_dict({ "extra": { "kudel": "broken" } })
	var s := KudelRules.state(m)
	assert_dict(s.done as Dictionary).is_empty()
	assert_array(s.rushnik as Array).is_empty()

func test_kudel_survives_a_save_round_trip() -> void:
	var m := _meta()
	m.bosses["kikimora"] = 1
	KudelRules.evaluate(m, _t())
	KudelRules.note_win(m, "hammer", 8)
	var back := MetaState.from_dict(m.to_dict())
	assert_bool(KudelRules.claimable(back, "kik1")).is_true()
	assert_int(int((KudelRules.state(back).ash_body as Dictionary).hammer)).is_equal(8)
