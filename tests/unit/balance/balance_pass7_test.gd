## Balance pass 7 (design/balance/balance-pass-7-2026-11-30.md): late-boss hp and
## live_k from the bot's damage a fight-second, Кикимора's contact softened.
extends GdUnitTestSuite

const LATE := ["likho", "yaga", "morena", "gorynych", "koschei"]

## hp / live_k, the model's TTK anchor: live_k lengthens the live fight only.
## Pass 6 set it; path to 9 (rune levels 1.35/1.7, the Дрын at location 1 in the
## model) moved it so run_sim keeps 80 / 88 / 95 / 101 s on Былина ash 0.
const PASS6_HP := {"likho": 1696, "yaga": 680, "morena": 2009, "gorynych": 1447, "koschei": 2140}

func test_live_factor_keeps_the_model_ttk_of_pass_6() -> void:
	var b := Tune.table("bosses")
	for id: String in PASS6_HP:
		var row: Dictionary = b[id]
		# boss x3 (2026-12-01): the anchors are the pre-x3 hp (hp / boss_x3_hp)
		var model_hp := float(row.hp) / Tune.f("boss_x3_hp") / float(row.get("live_k", 1.0))
		assert_float(model_hp).override_failure_message("%s hp/live_k %.0f" % [id, model_hp]).is_equal_approx(float(PASS6_HP[id]), float(PASS6_HP[id]) * 0.02)
	assert_float(float((b.kikimora as Dictionary).get("live_k", 1.0))).is_equal(1.0)

## Boss pace 2026-12-02 (design/balance/boss-pace-2026-12-02.md): the longer
## pauses between his moves let the god bot end Кощей's fight in x0.60 the time
## (paired seeds 500-507), so his live_k went 1.76 -> 2.46; the top of the
## spread was 2.0 before it.
func test_live_factor_stays_inside_the_measured_spread() -> void:
	var b := Tune.table("bosses")
	for id: String in LATE:
		assert_float(float((b[id] as Dictionary).get("live_k", 1.0))).override_failure_message(id).is_between(1.0, 2.5)

func test_kikimora_contact_is_softened_to_half() -> void:
	var row: Dictionary = Tune.table("bosses").kikimora
	# path to 9 R5.5: dmg 18 -> 14, contact_mult 0.5 kept, so a touch was 7;
	# boss x3 (2026-12-01): dmg 14 -> 24, a touch 12
	# boss pace (2026-12-02): dmg 24 -> 29, contact_mult 0.5 -> 0.414, the touch stays 12
	assert_float(float(row.dmg) * float(row.contact_mult)).is_equal_approx(12.0, 0.05)

func test_kikimora_touch_is_free_while_she_sinks_or_lies_open() -> void:
	for state: String in ["dive", "open", "down"]:
		assert_bool(KikimoraBoss.touch_off(state)).override_failure_message(state).is_true()

func test_kikimora_touch_still_hurts_while_she_walks_or_lunges() -> void:
	for state: String in ["walk", "lunge"]:
		assert_bool(KikimoraBoss.touch_off(state)).override_failure_message(state).is_false()

func test_fire_vent_death_names_its_killer() -> void:
	var vent: FireVent = auto_free(FireVent.new())
	assert_array(RunDirector.hazard_killer(vent)).is_equal(["fire_vent", "огненная отдушина"])

func test_enemy_is_not_a_hazard_killer() -> void:
	var n: Node2D = auto_free(Node2D.new())
	assert_array(RunDirector.hazard_killer(n)).is_empty()

func test_enemy_shot_keeps_its_shooter_name_for_the_hit() -> void:
	var e := auto_free(EnemyRoster.make("crawler")) as Enemy
	e.kind_id = "crawler"  # set in _ready outside a tree
	var s: EnemyShot = e.fire(Vector2.ZERO, Vector2.RIGHT, 8.0, 10.0, 1.0)
	auto_free(s)
	assert_str(s.source_id).is_equal("crawler")
	assert_str(s.source_name).is_not_empty()

func test_phase_change_blow_stops_at_the_mark() -> void:
	# marks [0.66, 0.33]: a blow from 70 % to 50 % enters phase 2 and stops just under 66 %
	assert_float(LairBoss.shift_hp(500.0, 1000.0, [0.66, 0.33], 2)).is_equal(659.0)

func test_phase_change_keeps_hp_above_the_mark() -> void:
	assert_float(LairBoss.shift_hp(700.0, 1000.0, [0.66, 0.33], 1)).is_equal(700.0)

func test_boss_takes_no_damage_during_its_phase_change() -> void:
	var b := auto_free(EnemyRoster.make("crawler")) as Enemy
	assert_bool(b.damage_immune()).is_false()
	var lb := LairBoss.new()
	lb.anim = 10.0
	lb.shift_end = 11.0
	assert_bool(lb.damage_immune()).is_true()
	lb.anim = 11.5
	assert_bool(lb.damage_immune()).is_false()
	lb.free()

class SpyHero extends Player:
	var got := 0.0
	func hurt(hit: Hit) -> float:
		got += hit.dmg
		return hit.dmg

func test_boss_body_does_not_hurt_during_its_phase_change() -> void:
	# path to 9 F.7: the ward stops both sides' damage, body touch included
	var lb := LairBoss.new()
	lb.stats = {"dmg": 10.0, "contact_mult": 1.0, "lunge_contact_mult": 1.0, "w": 100, "h": 100}
	lb.w = 100
	lb.h = 100
	lb.st = "lunge"  # an active body (a passive one hits for contact_idle_mult)
	var spy := SpyHero.new()
	lb.target = spy
	lb.position = Vector2(500, 500)
	spy.position = Vector2(500, 500)
	lb.anim = 10.0
	lb.shift_end = 11.0
	lb._touch_hero()
	assert_float(spy.got).is_equal(0.0)
	lb.anim = 11.5
	lb._touch_hero()
	assert_float(spy.got).is_greater(0.0)
	lb.free()
	spy.free()
