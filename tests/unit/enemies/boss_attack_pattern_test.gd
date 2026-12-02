## Review P0-13: boss attacks follow a pattern, not a memoryless lottery.
extends GdUnitTestSuite

const W := [40, 30, 30]

func _roll_many(n: int, mult: float, seed: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var hist: Array = []
	for _i in n:
		hist.append(LairBoss.pick_attack(rng.randf(), LairBoss.vary_weights(W, hist.slice(-4), mult)))
	return hist

func test_vary_weights_no_history_unchanged() -> void:
	assert_array(LairBoss.vary_weights(W, [], 0.2)).is_equal([40.0, 30.0, 30.0])

func test_vary_weights_last_attack_scaled() -> void:
	assert_array(LairBoss.vary_weights(W, [1], 0.2)).is_equal([40.0, 6.0, 30.0])

func test_vary_weights_twice_in_a_row_blocked() -> void:
	assert_array(LairBoss.vary_weights(W, [2, 0, 0], 0.2)).is_equal([0.0, 30.0, 30.0])

func test_vary_weights_single_attack_still_allowed() -> void:
	assert_array(LairBoss.vary_weights([10, 0], [0, 0], 0.2)).is_equal([10.0, 0.0])

func test_thousand_rolls_never_three_in_a_row() -> void:
	var h := _roll_many(1000, 0.2, 7)
	var triples := 0
	var repeats := 0
	for i in range(1, h.size()):
		if h[i] == h[i - 1]:
			repeats += 1
			if i >= 2 and h[i - 2] == h[i]:
				triples += 1
	assert_int(triples).is_equal(0)
	# memoryless rolls repeat ~34% of the time; with memory well under 15%
	assert_float(repeats / 999.0).is_less(0.15)

func test_thousand_rolls_every_attack_used() -> void:
	var h := _roll_many(1000, 0.2, 11)
	for i in W.size():
		assert_int(h.count(i)).is_greater(200)
