## Кладовик's debt on the hero (bestiary §3.5 Кощей 4, debt_mark): the next
## blow that hurts the hero is multiplied, once; the debt fades after its time
## or when the Кладовик who laid it dies. Kept on the Player node as meta so the
## hero needs no field of its own; Player.hurt asks take().
class_name DebtMark
extends RefCounted

const META: StringName = &"debt_mark"

## Lays a debt ×`mult` on `p` for `time` s from `source` (a new one replaces the old).
static func lay(p: Node, mult: float, time: float, source: Node) -> void:
	if p == null:
		return
	p.set_meta(META, { "mult": mult, "t": time, "src": source })

## True while `p` owes.
static func owes(p: Node) -> bool:
	return p != null and p.has_meta(META)

## Multiplier the next blow on `p` takes (1 = no debt); clears the debt.
static func take(p: Node) -> float:
	if not owes(p):
		return 1.0
	var d: Dictionary = p.get_meta(META)
	p.remove_meta(META)
	if p is Node2D and (p as Node2D).is_inside_tree():
		Audio.play_at(&"heavy_thud", (p as Node2D).position, -1, 0.8)
	return float(d.get("mult", 1.0))

## Counts the debt of `p` down by `dt` (the Кладовик who laid it ticks it);
## true while it still holds.
static func tick(p: Node, dt: float) -> bool:
	if not owes(p):
		return false
	var d: Dictionary = p.get_meta(META)
	d["t"] = float(d.get("t", 0.0)) - dt
	if float(d.t) <= 0.0:
		p.remove_meta(META)
		return false
	return true

## Drops the debt of `p` when `source` laid it (the Кладовик died).
static func forgive(p: Node, source: Node) -> void:
	if owes(p) and (p.get_meta(META) as Dictionary).get("src") == source:
		p.remove_meta(META)

## Seconds left of the debt (0 = none).
static func left(p: Node) -> float:
	return float((p.get_meta(META) as Dictionary).get("t", 0.0)) if owes(p) else 0.0
