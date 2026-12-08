extends GdUnitTestSuite
## Owner bug 2026-12-08 (cave): «все так же летает, он касается земли только
## одним краешком … пусть самая правая граница будет касаться поверхности, если
## сундук будет уходить чуть-чуть вниз текстуры, ничего страшного».
## The chest frames are drawn in 3/4 view: the front corner is the lowest point
## and the bottom edges climb away from it, so a chest whose lowest pixel sat on
## the floor line touched the ground with one corner. Every location chest is
## now drawn sunk so its right edge reaches the floor line.

const INDEX := "res://assets/art/props/chest/index.json"
const ALPHA := 0.5

func _keys() -> Array:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(INDEX))
	return d.keys().filter(func(k: String) -> bool: return not k.begins_with("_"))

## Lowest opaque row (+1) of column `x`, or -1.
func _bottom(img: Image, x: int) -> int:
	for y in range(img.get_height() - 1, -1, -1):
		if img.get_pixel(x, y).a > ALPHA:
			return y + 1
	return -1

## Local y (floor line 0) of the chest's bottom at fraction `f` of its width.
func _edge_y(key: String, f: float) -> float:
	var img := (load("res://assets/art/props/chest/%s_1.webp" % key) as Texture2D).get_image()
	if img.is_compressed():
		img.decompress()
	var x0 := img.get_width()
	var x1 := -1
	for x in img.get_width():
		if _bottom(img, x) >= 0:
			x0 = mini(x0, x)
			x1 = maxi(x1, x)
	var r := Chest.frame_rect(key, Tune.f("chest_art_h"))
	var ys: Array = []
	for i in range(-2, 3):
		var x := clampi(int(round(x0 + (x1 - x0) * f)) + i, 0, img.get_width() - 1)
		ys.append(_bottom(img, x))
	ys.sort()
	return r.position.y + float(ys[2]) * r.size.y / img.get_height()

func test_every_chest_touches_the_floor_with_its_right_edge() -> void:
	var bad: Array = []
	for k: String in _keys():
		var y := _edge_y(k, 0.9)
		if y < -0.5:
			bad.append("%s right edge %.1f px over the floor" % [k, -y])
	assert_array(bad).is_empty()

func test_no_chest_sinks_past_a_third_of_its_height() -> void:
	var h := Tune.f("chest_art_h")
	var bad: Array = []
	for k: String in _keys():
		for f: float in [0.3, 0.4, 0.5]:
			var y := _edge_y(k, f)
			if y > h / 3.0:
				bad.append("%s sinks %.1f px at %.1f" % [k, y, f])
	assert_array(bad).is_empty()
