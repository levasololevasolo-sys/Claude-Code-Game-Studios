## «Закон нечисти» (redesign-plan СВ-2, У-7): LoreRule pure rules and the data.
extends GdUnitTestSuite

const CFG: Dictionary = { "habit_kills": 10, "full_kills": 30 }

func _enemies() -> Dictionary:
	return Tune.table("enemies")

func test_every_swamp_kind_has_a_family_rule() -> void:
	var intro: Dictionary = (Tune.table("locations").get("1", {}) as Dictionary).get("intro", {})
	assert_int(intro.size()).is_greater(0)
	for k: String in intro:
		var r := LoreRule.rule_of(k, _enemies())
		assert_bool(r.is_empty()).override_failure_message("no rule for " + k).is_false()

func test_every_elite_mark_has_a_rule() -> void:
	for m: String in Tune.get_value("elite_marks"):
		var r := LoreRule.mark_rule(m, _enemies())
		assert_str(String(r.get("id", ""))).override_failure_message(m).is_equal("mark_" + m)

func test_every_rule_names_a_known_remedy_effect_and_reveal() -> void:
	var cfg: Dictionary = Tune.data.lore
	var lt := LoreRule.lore_table(_enemies())
	var all: Array = []
	for f: String in lt.families:
		all.append(lt.families[f].lore_rule)
	for m: String in lt.marks:
		all.append(lt.marks[m].lore_rule)
	assert_int(lt.families.size()).is_greater_equal(8)
	for r: Dictionary in all:
		assert_bool((cfg.remedies as Dictionary).has(r.trigger)).override_failure_message(str(r)).is_true()
		assert_bool((cfg.effects as Dictionary).has(r.effect)).override_failure_message(str(r)).is_true()
		assert_bool(String(r.reveal) in ["light", "light_over"]).is_true()

func test_every_remedy_but_flare_is_carried_by_a_secondary_weapon() -> void:
	var tags := {}
	var subs := Tune.table("subweapons")
	for id: String in subs:
		if subs[id] is Dictionary and (subs[id] as Dictionary).has("lore_tag"):
			tags[String(subs[id].lore_tag)] = true
	for rem: String in Tune.data.lore.remedies:
		if rem != "flare":
			assert_bool(tags.has(rem)).override_failure_message(rem).is_true()

func test_family_of_a_listed_kind_and_a_row_override() -> void:
	var t := { "_lore": { "families": { "upyr": { "kinds": ["a"], "lore_rule": { "trigger": "poppy", "effect": "count", "reveal": "light" } } } },
		"a": {}, "b": { "lore_rule": { "family": "upyr", "reveal": "light_over" } }, "c": { "base": "a" }, "d": {} }
	assert_str(LoreRule.family_of("a", t)).is_equal("upyr")
	assert_str(String(LoreRule.rule_of("b", t).reveal)).is_equal("light_over")
	assert_str(String(LoreRule.rule_of("b", t).trigger)).is_equal("poppy")
	assert_str(LoreRule.family_of("c", t)).is_equal("upyr")
	assert_bool(LoreRule.rule_of("d", t).is_empty()).is_true()

func test_an_elite_answers_to_its_mark_rule_first_then_the_family() -> void:
	var rs := LoreRule.rules_for("thrower", "ward", _enemies())
	assert_int(rs.size()).is_equal(2)
	assert_str(String(rs[0].id)).is_equal("mark_ward")
	assert_str(String(rs[1].id)).is_equal("upyr")
	assert_int(LoreRule.rules_for("thrower", "", _enemies()).size()).is_equal(1)

func test_hit_tag_reads_the_remedy_or_the_flare() -> void:
	var h := Hit.make(Hit.Kind.PROJECTILE, 1.0, 0.0, 0.0)
	h.mods["lore_tag"] = "salt"
	assert_str(LoreRule.hit_tag(h)).is_equal("salt")
	assert_str(LoreRule.hit_tag(Hit.make(Hit.Kind.FLARE, 1.0, 0.0, 0.0))).is_equal("flare")
	assert_str(LoreRule.hit_tag(Hit.make(Hit.Kind.STRIKE, 1.0, 0.0, 0.0))).is_equal("")

func test_sign_shows_in_light_hides_in_dark_and_overcharge_shows_all() -> void:
	assert_bool(LoreRule.sign_visible("light", true, false, 1, 1)).is_true()
	assert_bool(LoreRule.sign_visible("light", false, false, 3, 1)).is_false()
	assert_bool(LoreRule.sign_visible("light", true, false, 0, 1)).is_false()
	assert_bool(LoreRule.sign_visible("light_over", true, false, 3, 1)).is_false()
	assert_bool(LoreRule.sign_visible("light_over", false, true, 0, 1)).is_true()
	assert_bool(LoreRule.sign_visible("light", false, true, 0, 1)).is_true()

func test_letopis_steps_met_then_ten_kills_then_full() -> void:
	assert_int(LoreRule.level_for(false, 0, false, CFG)).is_equal(0)
	assert_int(LoreRule.level_for(true, 0, false, CFG)).is_equal(1)
	assert_int(LoreRule.level_for(true, 9, false, CFG)).is_equal(1)
	assert_int(LoreRule.level_for(true, 10, false, CFG)).is_equal(2)
	assert_int(LoreRule.level_for(true, 30, false, CFG)).is_equal(3)
	assert_int(LoreRule.level_for(true, 1, true, CFG)).is_equal(3)

func test_notes_go_into_meta_lore_level_and_never_drop() -> void:
	var m := MetaState.new()
	assert_int(LoreRule.note_met(m, "upyr", CFG)).is_equal(1)
	for i in 10:
		LoreRule.note_kill(m, "upyr", false, CFG)
	assert_int(int(m.lore_level.upyr)).is_equal(2)
	LoreRule.note_kill(m, "mark_ward", true, CFG)
	assert_int(int(m.lore_level.mark_ward)).is_equal(3)
	LoreRule.note_met(m, "mark_ward", CFG)
	assert_int(int(m.lore_level.mark_ward)).is_equal(3)

func test_lore_level_survives_a_save_round_trip() -> void:
	var m := MetaState.new()
	m.lore_level = { "upyr": 2 }
	m.lore_kills = { "upyr": 12 }
	var back := MetaState.from_dict(JSON.parse_string(JSON.stringify(m.to_dict())))
	assert_int(int(back.lore_level.upyr)).is_equal(2)
	assert_int(int(back.lore_kills.upyr)).is_equal(12)
	assert_bool(MetaState.from_dict({}).lore_level.is_empty()).is_true()

func test_finish_needs_an_elite_an_open_window_and_a_finishing_hit() -> void:
	var r := { "trigger": "poppy" }
	assert_bool(LoreRule.can_finish(true, true, false, "flare", false, r)).is_true()
	assert_bool(LoreRule.can_finish(true, true, false, "", true, r)).is_true()
	assert_bool(LoreRule.can_finish(true, true, false, "poppy", false, r)).is_true()
	assert_bool(LoreRule.can_finish(true, false, true, "flare", false, r)).is_true()
	assert_bool(LoreRule.can_finish(true, false, false, "flare", false, r)).is_false()
	assert_bool(LoreRule.can_finish(false, true, false, "flare", false, r)).is_false()
	assert_bool(LoreRule.can_finish(true, true, false, "salt", false, r)).is_false()

func test_codex_text_grows_by_step() -> void:
	var entry := { "habit": "считает мак", "tale": "сказка" }
	var r := { "trigger": "poppy", "reveal": "light" }
	var cfg: Dictionary = Tune.data.lore
	assert_str(LoreRule.codex_text(entry, r, 0, cfg, "")).is_equal("???")
	assert_str(LoreRule.codex_text(entry, r, 1, cfg, "")).not_contains("считает мак")
	assert_str(LoreRule.codex_text(entry, r, 2, cfg, "")).contains("считает мак")
	assert_str(LoreRule.codex_text(entry, r, 2, cfg, "")).not_contains("сказка")
	assert_str(LoreRule.codex_text(entry, r, 3, cfg, "")).contains("сказка")

func test_codex_lists_every_rule_and_opens_a_met_one() -> void:
	var m := MetaState.new()
	var es := LoreRule.codex_entries(m, _enemies(), Tune.data.lore)
	var lt := LoreRule.lore_table(_enemies())
	assert_int(es.size()).is_equal(lt.families.size() + lt.marks.size())
	assert_bool(es.any(func(e: Dictionary) -> bool: return e.known)).is_false()
	m.lore_level = { "upyr": 1 }
	es = LoreRule.codex_entries(m, _enemies(), Tune.data.lore)
	assert_int(es.filter(func(e: Dictionary) -> bool: return e.known).size()).is_equal(1)

func _elite(kind: String, mark: String) -> Enemy:
	var e: Enemy = auto_free(EnemyRoster.make(kind))
	e.mark = mark
	e.setup()
	e.lore = LoreRule.attach(e)
	e.lore.meta = MetaState.new()
	return e

func _remedy(tag: String, dmg: float = 1.0) -> Hit:
	var h := Hit.make(Hit.Kind.PROJECTILE, dmg, 0.0, 0.0)
	h.mods["lore_tag"] = tag
	return h

func test_a_remedy_opens_the_window_stuns_and_drops_the_ward() -> void:
	# Arrange
	var e := _elite("thrower", "ward")
	assert_float(e.ward).is_greater(0.0)
	# Act
	e.hurt(_remedy("poppy"))
	# Assert
	assert_float(e.lore.window_t).is_greater(0.0)
	assert_float(e.stun).is_greater(0.0)
	assert_float(e.ward).is_equal(0.0)
	assert_bool(e.dead).is_false()
	assert_int(LoreRule.level_of(e.lore.meta, "mark_ward")).is_equal(1)

func test_a_flare_in_the_window_finishes_the_elite_by_the_rule() -> void:
	# Arrange
	var e := _elite("thrower", "blast")
	e.hurt(_remedy("aspen"))
	var flare := Hit.make(Hit.Kind.FLARE, 1.0, 0.0, 0.0)
	# Act
	e.hurt(flare)
	# Assert
	assert_bool(e.dead).is_true()
	assert_bool(bool(flare.mods.get("lore_finish", false))).is_true()
	assert_float(e.mark_blast_t).is_less(0.0)

func test_a_flare_without_the_window_only_hurts() -> void:
	var e := _elite("thrower", "ward")
	e.hurt(Hit.make(Hit.Kind.FLARE, 1.0, 0.0, 0.0))
	assert_bool(e.dead).is_false()
	assert_bool(e.lore.finished).is_false()

func test_an_ordinary_member_gets_a_shorter_stun_and_no_finisher() -> void:
	var e: Enemy = auto_free(EnemyRoster.make("thrower"))
	e.setup()
	e.lore = LoreRule.attach(e)
	e.lore.meta = MetaState.new()
	e.hurt(_remedy("poppy"))
	var full := float(Tune.data.lore.effects.count.stun)
	assert_float(e.stun).is_less(full)
	e.hurt(Hit.make(Hit.Kind.FLARE, 1.0, 0.0, 0.0))
	assert_bool(e.dead).is_false()

func test_a_kill_by_the_rule_opens_the_full_tale_in_meta() -> void:
	var e := _elite("thrower", "ward")
	e.hurt(_remedy("poppy"))
	e.hurt(Hit.make(Hit.Kind.FLARE, 1.0, 0.0, 0.0))
	assert_int(LoreRule.level_of(e.lore.meta, "mark_ward")).is_equal(3)
	assert_int(int(e.lore.meta.lore_kills.upyr)).is_equal(1)
