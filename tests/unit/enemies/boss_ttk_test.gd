## Review P1-3: a location boss takes 60-90 s with the base sword on Былина.
## Model: strike_dmg x the sword's dmg, BLOWS_PER_S swings while in reach,
## UPTIME share of the fight spent hitting (the rest is dodging and waiting).
extends GdUnitTestSuite

## About 1.6 swings a second in a 3-hit combo with its recovery.
const BLOWS_PER_S: float = 1.6
## The hero hits about 40% of the fight (boss wind-ups, jumps, summons).
const UPTIME: float = 0.4

func _ttk(id: String) -> float:
	var hp := float(Tune.table("bosses")[id].hp)
	var dmg := Tune.f("strike_dmg") * float(Tune.table("weapons").blade.dmg)
	return hp / (dmg * BLOWS_PER_S * UPTIME)

func test_location_one_to_three_bosses_take_60_to_90_s() -> void:
	for id in ["kikimora", "likho", "morena"]:
		assert_float(_ttk(id)).is_between(60.0, 90.0)
