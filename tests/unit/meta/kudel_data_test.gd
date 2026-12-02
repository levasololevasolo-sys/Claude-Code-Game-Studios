## «Кудель Пряхи» shipped data (ТЗ-LO-01 acceptance): 72 tasks, RU and EN on
## each, known kinds, every boss / host / body id real, rewards well formed.
extends GdUnitTestSuite

func test_72_tasks_with_ru_and_en_and_unique_ids() -> void:
	var t := KudelRules.table()
	var list := KudelRules.tasks(t)
	assert_int(list.size()).is_equal(72)
	var seen := {}
	for x: Dictionary in list:
		assert_bool(seen.has(x.id)).override_failure_message("repeat %s" % x.id).is_false()
		seen[x.id] = true
		for k in ["name", "desc", "name_en", "desc_en"]:
			assert_str(String(x.get(k, ""))).override_failure_message("%s lacks %s" % [x.id, k]).is_not_empty()
		assert_bool(String(x.kind) in KudelRules.KINDS).override_failure_message("%s kind %s" % [x.id, x.kind]).is_true()
		assert_bool((t.groups as Dictionary).has(String(x.group))).is_true()

func test_ids_point_at_real_bosses_hosts_and_bodies() -> void:
	var t := KudelRules.table()
	var bosses := {}
	var locs := Tune.table("locations")
	for k: String in locs:
		var row: Variant = locs[k]
		if row is Dictionary:
			bosses[String(row.get("boss", ""))] = true
			if row.get("alt_boss") is Dictionary:
				bosses[String((row.alt_boss as Dictionary).get("boss", ""))] = true
	var bodies := {}
	for id: String in Tune.table("weapons"):
		if Tune.table("weapons")[id] is Dictionary:
			bodies[String((Tune.table("weapons")[id] as Dictionary).get("body", ""))] = true
	var hosts: Dictionary = Tune.table("mini_bosses")
	for x: Dictionary in KudelRules.tasks(t):
		var a: Dictionary = x.args
		match String(x.kind):
			"boss_beaten":
				assert_bool(bosses.has(String(a.boss))).override_failure_message("boss %s" % a.boss).is_true()
			"host_beaten":
				assert_bool(hosts.has(String(a.host))).override_failure_message("host %s" % a.host).is_true()
			"ash_win_body":
				assert_bool(bodies.has(String(a.body))).override_failure_message("body %s" % a.body).is_true()
				assert_bool((t.bodies as Dictionary).has(String(a.body))).is_true()

func test_rewards_are_well_formed() -> void:
	var t := KudelRules.table()
	var res := MetaState.defaults().res as Dictionary
	for x: Dictionary in KudelRules.tasks(t):
		var r: Dictionary = x.reward
		match String(r.type):
			"embers", "fern":
				assert_int(int(r.n)).is_greater(0)
			"res":
				assert_bool(res.has(String(r.id))).override_failure_message("res %s" % r.id).is_true()
			"rushnik":
				assert_bool(KudelRules.rushnik_row(String(r.id), t).is_empty()).is_false()
				assert_int(KudelRules.rushnik_colors(String(r.id), t).size()).is_greater_equal(2)
			"line":
				assert_str(String(((t.lines as Dictionary).get(String(r.id), {}) as Dictionary).get("ru", ""))).is_not_empty()
			_:
				fail("%s: reward type %s" % [x.id, r.type])

func test_no_task_mentions_cutting_limbs() -> void:
	for x: Dictionary in KudelRules.tasks(KudelRules.table()):
		var s := (String(x.name) + String(x.desc)).to_lower()
		for w in ["отсеч", "отруб", "конечност"]:
			assert_bool(s.contains(w)).override_failure_message(String(x.id)).is_false()
