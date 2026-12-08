## Owner bug 2026-12-08: «дерево растёт из избушки». A glowing stump (VfxLamps
## rotlight) stood on the ridge of a Koschei izba roof: the level's floor tops
## (LevelRoom.surfaces) counted the roof's one-way cells, so lamps and grass
## grew on roofs, platforms and inside houses. Growing things now stand only on
## ground: a `#` cell with open air over it (LevelRoom.layout.ground).
extends GdUnitTestSuite

const SEEDS := 8
const HOUSE := "hdr"

func _level(tier: int, s: int) -> Dictionary:
	var loc: Dictionary = Tune.table("locations").get(str(tier), {})
	var t := LevelGen.with_seals(LevelGen.tuning_for(Tune.data), Tune.table("artifacts"), tier)
	return LevelGen.build(LevelGen.level_seed(s, tier), tier, LevelGen.library(String(loc.get("lib", "swamp"))), t, {})

## What is wrong with a growing thing whose foot is at world `p`, "" when it
## stands on ground.
func _ground_problem(lr: LevelRoom, p: Vector2) -> String:
	var under := lr.at(lr.cell_of(p + Vector2(0, 4)))
	var over := lr.at(lr.cell_of(p - Vector2(0, 4)))
	if under != "#":
		return "on '%s'" % under
	if HOUSE.contains(over):
		return "inside a house ('%s')" % over
	return ""

func _rooms() -> Array:
	var out: Array = []
	for tier in [1, 2, 3, 4, 5]:
		for s in SEEDS:
			var lr: LevelRoom = auto_free(LevelRoom.new())
			lr.build_level(_level(tier, 1000 + s))
			out.append([tier, s, lr])
	return out

func test_every_lamp_stands_on_ground() -> void:
	var lamp_spec := {"every": 600.0, "kind": "rotlight"}
	var bad: Array = []
	var n := 0
	for row: Array in _rooms():
		var lr: LevelRoom = row[2]
		var lamps: VfxLamps = auto_free(VfxLamps.new())
		lamps.spec = lamp_spec
		lamps.build(lr.layout, 0.0)
		for p: Vector2 in lamps.at:
			n += 1
			var why := _ground_problem(lr, p)
			if why != "":
				bad.append("tier %d seed %d lamp at %s %s" % [row[0], row[1], str(p), why])
	assert_int(n).is_greater(40)
	assert_array(bad).is_empty()

func test_grass_grows_only_on_ground() -> void:
	var bad: Array = []
	for row: Array in _rooms():
		var lr: LevelRoom = row[2]
		var g: VfxGrass = auto_free(VfxGrass.new())
		g.spec = {"every": [40, 60]}
		g.build(lr.layout, 0.0)
		for i in g.x.size():
			var why := _ground_problem(lr, Vector2(g.x[i], g.y[i] - 1.0))
			if why != "":
				bad.append("tier %d seed %d tuft at %.0f,%.0f %s" % [row[0], row[1], g.x[i], g.y[i], why])
	assert_array(bad.slice(0, 12)).is_empty()
