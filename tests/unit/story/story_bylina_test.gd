## Былина Баюна (redesign Н-3, И-7): line conditions, most-specific pick,
## rotation, Russian plurals, text fields and the bank itself.
extends GdUnitTestSuite

const POOL: Array = [
	{ "id": "plain", "ru": "p", "when": {} },
	{ "id": "dead", "ru": "d", "when": { "outcome": "dead" } },
	{ "id": "dead_ram", "ru": "r", "when": { "outcome": "dead", "role": "ram" } },
	{ "id": "dead_b", "ru": "d2", "when": { "outcome": "dead" } },
]

func _f(over: Dictionary = {}) -> Dictionary:
	var f := { "outcome": "dead", "tier": 1, "runs": 4, "first": false, "gods": ["perun"], "kills": 12,
		"rooms": 5, "bosses": 0, "ash": 0, "needle": false, "killer": "Трясинник", "role": "ram",
		"boss_killer": false, "boss": "Кикимора Болотная", "hero": "Нитка" }
	f.merge(over, true)
	return f

func test_most_specific_line_wins() -> void:
	assert_str(String(Bylina.pick(POOL, _f(), 0).id)).is_equal("dead_ram")

func test_equal_lines_rotate_by_turn() -> void:
	var f := _f({ "role": "thrower" })
	assert_str(String(Bylina.pick(POOL, f, 0).id)).is_equal("dead")
	assert_str(String(Bylina.pick(POOL, f, 1).id)).is_equal("dead_b")

func test_plain_line_when_nothing_specific_holds() -> void:
	assert_str(String(Bylina.pick(POOL, _f({ "outcome": "home" }), 0).id)).is_equal("plain")

func test_when_keys_hold_or_fail() -> void:
	var f := _f()
	assert_bool(Bylina.when_ok({ "god": "perun", "kills_min": 10, "tier": 1 }, f)).is_true()
	assert_bool(Bylina.when_ok({ "god": "veles" }, f)).is_false()
	assert_bool(Bylina.when_ok({ "kills_max": 3 }, f)).is_false()
	assert_bool(Bylina.when_ok({ "outcome": ["home", "dead"] }, f)).is_true()
	assert_bool(Bylina.when_ok({ "gods_max": 0 }, f)).is_false()
	assert_bool(Bylina.when_ok({ "no_such_key": 1 }, f)).is_false()

func test_russian_plural_forms() -> void:
	assert_int(Bylina.plural_i(1)).is_equal(0)
	assert_int(Bylina.plural_i(21)).is_equal(0)
	assert_int(Bylina.plural_i(3)).is_equal(1)
	assert_int(Bylina.plural_i(12)).is_equal(2)
	assert_int(Bylina.plural_i(11)).is_equal(2)
	assert_int(Bylina.plural_i(25)).is_equal(2)

func test_fill_puts_numbers_words_and_names() -> void:
	var pl := { "kills": ["нечистого", "нечистых", "нечистых"] }
	var s := Bylina.fill("{hero} положил {kills} {kills_w}. {killer}", _f({ "kills": 1 }), pl)
	assert_str(s).is_equal("Нитка положил 1 нечистого. Трясинник")

func test_compose_gives_three_lines_from_the_bank() -> void:
	var lines := Bylina.compose(Tune.table("bayun"), _f(), 4)
	assert_int(lines.size()).is_equal(3)
	for l in lines:
		assert_bool(l.contains("{")).override_failure_message(l).is_false()

func test_compose_win_with_needle_ends_on_the_needle() -> void:
	var lines := Bylina.compose(Tune.table("bayun"), _f({ "outcome": "win", "needle": true, "tier": 5, "role": "" }), 0)
	assert_str(lines[2]).contains("иглу")

func test_bank_has_60_to_80_lines_with_unique_ids() -> void:
	var bank := Tune.table("bayun")
	var ids := {}
	var n := 0
	for slot: String in Bylina.SLOTS:
		for l: Dictionary in bank.get(slot, []):
			assert_bool(ids.has(l.id)).override_failure_message(String(l.id)).is_false()
			ids[l.id] = true
			# every `when` key is known (an unknown one would silently never hold)
			for k: String in (l.get("when", {}) as Dictionary):
				assert_array(["outcome", "tier", "first", "needle", "boss_killer", "role", "god", "gods_min", "gods_max",
					"runs_min", "kills_min", "rooms_min", "bosses_min", "ash_min", "kills_max"]).override_failure_message(k).contains([k])
			n += 1
	assert_int(n).is_between(60, 80)

func test_every_slot_has_a_line_for_any_run() -> void:
	var bank := Tune.table("bayun")
	for slot: String in Bylina.SLOTS:
		for o: String in ["dead", "home", "win", "quit"]:
			assert_bool(Bylina.pick(bank.get(slot, []), _f({ "outcome": o }), 0).is_empty()).is_false()
