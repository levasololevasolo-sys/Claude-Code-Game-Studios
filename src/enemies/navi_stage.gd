## Навьи стадии боссов (design/gdd/navi-turns.md §3.6, F4): the pure maths of
## the extra phase(s) a boss gets after its last phase on a high виток. A stage
## row is a navi.json "boss_stages" entry ({from, id, name, hp_share, rest,
## fast, line, moves}). With no open stages every helper is identity (hp ×1,
## the old marks unchanged), so виток 0 stays byte-for-byte the old fight.
## LairBoss uses it; the numbers come from assets/data/navi.json only.
class_name NaviStage
extends RefCounted

## s: the sum of hp_share of the open stages (0 with none).
static func share_sum(stages: Array) -> float:
	var s := 0.0
	for r: Variant in stages:
		if r is Dictionary:
			s += maxf(float((r as Dictionary).get("hp_share", 0.0)), 0.0)
	return s

## Boss max hp multiplier of the stages: 1 + s (F4).
static func hp_mult(stages: Array) -> float:
	return 1.0 + share_sum(stages)

## An old hp mark m on the extended bar: (s + m)/(1 + s) (F4). s = 0 keeps m.
static func remap_mark(m: float, s: float) -> float:
	if s <= 0.0:
		return m
	return (s + m) / (1.0 + s)

## The entry marks of the stages: stage k starts at S_k/(1 + s), S_k = the sum
## of the shares from stage k to the last (Кощей on 15: 0.333, 0.133).
static func stage_marks(stages: Array) -> Array:
	var s := share_sum(stages)
	var out: Array = []
	for k in stages.size():
		var rest := share_sum(stages.slice(k))
		out.append(rest / (1.0 + s))
	return out

## Every phase mark of the fight with the stages: the old marks remapped, then
## the stage marks (falling order kept). No stages: a copy of `old`.
static func marks(old: Array, stages: Array) -> Array:
	var s := share_sum(stages)
	var out: Array = []
	for m: Variant in old:
		out.append(remap_mark(float(m), s))
	out.append_array(stage_marks(stages))
	return out

## Old hp marks of another kind (summons) remapped onto the extended bar.
static func remap_marks(old: Array, stages: Array) -> Array:
	var s := share_sum(stages)
	var out: Array = []
	for m: Variant in old:
		out.append(remap_mark(float(m), s))
	return out

## Stage number (1..) of `phase` when the boss had `old_marks` marks before the
## stages; 0 while the fight is still in its old phases.
static func stage_of(phase: int, old_marks: int) -> int:
	return maxi(phase - (old_marks + 1), 0)

## Product of a law fx key (stage_fast, stage_rest_mult) of the laws in force at
## виток `n` (Закон Нави: ×1.15 fast, ×0.8 rest). 1.0 when no law has it.
static func law_mult(key: String, n: int, t: Dictionary) -> float:
	var k := 1.0
	for law: Variant in Navi.laws_at(n, t):
		var fx: Variant = (law as Dictionary).get("fx", {})
		if fx is Dictionary and (fx as Dictionary).has(key):
			k *= float((fx as Dictionary)[key])
	return k

## Timer speed-up of a stage at виток `n`: row fast × the laws' stage_fast.
static func fast_at(row: Dictionary, n: int, t: Dictionary) -> float:
	return float(row.get("fast", 1.0)) * law_mult("stage_fast", n, t)

## Seconds between the stage's moves at виток `n`: row rest × the laws' stage_rest_mult.
static func rest_at(row: Dictionary, n: int, t: Dictionary) -> float:
	return float(row.get("rest", 1.0)) * law_mult("stage_rest_mult", n, t)

## Ids of the stage's moves, in table order.
static func move_ids(row: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for m: Variant in row.get("moves", []):
		out.append(String((m as Dictionary).get("id", "")))
	return out

## Weights of the stage's moves, in table order (for LairBoss.roll_attack).
static func weights(row: Dictionary) -> Array:
	var out: Array = []
	for m: Variant in row.get("moves", []):
		out.append(float((m as Dictionary).get("weight", 1.0)))
	return out

## Colour look of the stage: the row's tint/glow, else boss_stages._style,
## else the given defaults. Returns {tint: Color, glow: Color, k: float}.
static func style(row: Dictionary, t: Dictionary) -> Dictionary:
	var base: Dictionary = (t.get("boss_stages", {}) as Dictionary).get("_style", {})
	return {
		"tint": Color(String(row.get("tint", base.get("tint", "#9ab4ff")))),
		"glow": Color(String(row.get("glow", base.get("glow", "#7dffe0")))),
		"k": float(row.get("tint_k", base.get("tint_k", 0.45))),
	}

## hp after a stage heal of k × max_hp (Горыныч's head that regrows, Кощей's
## missed egg): never above max_hp nor back over the stage's entry mark `mark`
## (the fight never goes back a phase, navi-turns.md edge cases 10-11), and
## never lower than `hp`. Pure.
static func heal_capped(hp: float, max_hp: float, k: float, mark: float) -> float:
	var cap := minf(max_hp, mark * max_hp - 0.01)
	return maxf(hp, minf(hp + k * max_hp, cap))
