extends GdUnitTestSuite
## Boss pace (2026-12-02, design/balance/boss-pace-2026-12-02.md). The player:
## «они слишком много спамят атаками, нужно частоту уменьшить». A lair boss's
## pause after a move is (rest + extra) × tuning boss_rest_mult / fast, held at
## boss_rest_floor (LairBoss.rest_time); a mini-boss's is (rest + extra) ×
## mini_rest_mult / fast, held at mini_rest_floor (MiniBoss.rest_after).

const TUNE := { "boss_rest_mult": 1.7, "boss_rest_floor": 1.25, "boss_stage_rest_floor": 1.1,
	"mini_rest_mult": 1.6, "mini_rest_floor": 0.9 }

## Shortest gap between two moves the shipped data allows: the pause at the
## fastest phase plus the shortest wind-up (never under min_windup).
const BOSS_MIN_CYCLE := 1.9
const MINI_MIN_CYCLE := 1.6

func test_boss_rest_scales_with_the_pace() -> void:
	assert_float(LairBoss.rest_time(0.8, 0.0, 1.0, -1.0, TUNE)).is_equal_approx(1.36, 0.0001)
	assert_float(LairBoss.rest_time(1.1, 0.4, 1.0, -1.0, TUNE)).is_equal_approx(2.55, 0.0001)

func test_boss_rest_held_at_the_new_floor() -> void:
	# rest 0.8 in phase 3 (fast 1.3): 1.05 s raw, held at 1.25.
	assert_float(LairBoss.rest_time(0.8, 0.0, 1.3, -1.0, TUNE)).is_equal_approx(1.25, 0.0001)
	assert_float(LairBoss.rest_time(0.5, 0.0, 1.0, 0.3, TUNE)).is_equal_approx(1.1, 0.0001)
	assert_float(LairBoss.rest_time(0.5, 0.5, 1.0, 0.6, TUNE)).is_equal_approx(1.87, 0.0001)

func test_no_pace_key_keeps_the_old_rest() -> void:
	var old := { "boss_rest_floor": 0.8 }
	assert_float(LairBoss.rest_time(2.0, 0.0, 1.0, -1.0, old)).is_equal_approx(2.0, 0.0001)
	assert_float(MiniBoss.rest_after(0.6, 0.0, 1.2, {})).is_equal_approx(0.5, 0.0001)

func test_mini_rest_scales_and_has_a_floor() -> void:
	assert_float(MiniBoss.rest_after(0.9, 0.0, 1.0, TUNE)).is_equal_approx(1.44, 0.0001)
	# rest 0.5 at fast 1.2: was 0.42 s, now 0.67 raw held at 0.9.
	assert_float(MiniBoss.rest_after(0.5, 0.0, 1.2, TUNE)).is_equal_approx(0.9, 0.0001)

func test_shipped_pace_keys() -> void:
	assert_float(Tune.f("boss_rest_mult")).is_greater_equal(2.0)
	assert_float(Tune.f("boss_rest_floor")).is_greater_equal(1.4)
	assert_float(Tune.f("boss_stage_rest_floor")).is_greater_equal(1.2)
	assert_float(Tune.f("mini_rest_mult")).is_greater_equal(1.8)
	assert_float(Tune.f("mini_rest_floor")).is_greater_equal(1.0)

## Every lair boss row with its own rest: pause at its fastest phase plus its
## shortest *_wind is at least BOSS_MIN_CYCLE s (was 1.3 s before the pace pass).
func test_shipped_boss_rows_leave_a_gap_between_moves() -> void:
	var b: Dictionary = Tune.table("bosses")
	for id: String in b.keys():
		var row: Variant = b[id]
		if not (row is Dictionary) or not (row as Dictionary).has("rest"):
			continue
		var r: Dictionary = row
		var fast := maxf(float(r.get("phase_fast", 1.0)), float(r.get("phase_fast_3", 1.0)))
		var wind := 99.0
		for k: String in r.keys():
			if k.ends_with("_wind") and (r[k] is float or r[k] is int):
				wind = minf(wind, float(r[k]))
		if wind > 90.0:
			wind = 0.0
		var gap := LairBoss.rest_time(float(r.rest), 0.0, fast, -1.0, Tune.data) \
			+ LairBoss.windup(wind, fast, float(r.get("min_windup", 0.0)))
		assert_float(gap).override_failure_message("%s: %.2f s between moves" % [id, gap]).is_greater_equal(BOSS_MIN_CYCLE)

## Every mini-boss move: its pause at the row's fastest phase plus its wind-up
## is at least MINI_MIN_CYCLE s (was as low as 0.9 s).
func test_shipped_mini_moves_leave_a_gap() -> void:
	var m: Dictionary = Tune.table("mini_bosses")
	var defs: Dictionary = m.get("defaults", {})
	for id: String in m.keys():
		var row: Variant = m[id]
		if not (row is Dictionary) or not (row as Dictionary).has("moves") or not ((row as Dictionary).moves is Dictionary):
			continue
		var fast := 1.0
		for ph: Variant in (row as Dictionary).get("phases", []):
			if ph is Dictionary:
				fast = maxf(fast, float((ph as Dictionary).get("fast", 1.0)))
		var mw := float((row as Dictionary).get("min_windup", defs.get("min_windup", 0.5)))
		for mv_id: String in ((row as Dictionary).moves as Dictionary).keys():
			var mv: Dictionary = (row as Dictionary).moves[mv_id]
			var rest := float(mv.get("rest", (row as Dictionary).get("rest", defs.get("rest", 0.9))))
			var gap := MiniBoss.rest_after(rest, 0.0, fast, Tune.data) + LairBoss.windup(float(mv.get("wind", 0.8)), fast, mw)
			assert_float(gap).override_failure_message("%s/%s: %.2f s" % [id, mv_id, gap]).is_greater_equal(MINI_MIN_CYCLE)

## Горыныч: his rest timer ran while a head struck and lay, so it never held
## him back. Now he waits free_rest() s once every head is back at rest.
func test_gorynych_waits_once_the_heads_are_back() -> void:
	var g: GorynychBoss = auto_free(GorynychBoss.new())
	g.stats = { "rest": 0.7 }
	g.phase = 1
	assert_float(g.free_rest()).is_greater_equal(Tune.f("boss_rest_floor"))
	assert_float(g.free_rest()).is_equal_approx(LairBoss.rest_time(0.7, 0.0, g.fast(), -1.0, Tune.data), 0.0001)
