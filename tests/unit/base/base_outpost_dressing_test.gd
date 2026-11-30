## Застава floor and NPC places (OutpostDressing, assets/data/outpost.json):
## placement maths of build() and the integrity of the data file.
extends GdUnitTestSuite

const G: float = 640.0
## Fake textures by path: 100x200 px.
var _have: Dictionary = {}

func before_test() -> void:
	var img := Image.create(100, 200, false, Image.FORMAT_RGBA8)
	var t := ImageTexture.create_from_image(img)
	_have = { "a": t, "b": t }

func _load(path: String) -> Texture2D:
	return _have.get(path)

func _cfg(rows: Array) -> Dictionary:
	return { "pieces": rows }

func test_piece_at_a_station_stands_on_the_ground_beside_it() -> void:
	# Arrange
	var c := _cfg([{ "id": "loom", "tex": "a", "h": 100, "at": "dolya", "dx": -50, "dy": 4 }])
	# Act
	var out := OutpostDressing.build(c, "back", { "dolya": 560.0 }, G, _load)
	# Assert: 100 px tall keeps the 1:2 aspect, centred on 510, bottom at G + 4
	assert_int(out.size()).is_equal(1)
	assert_vector(out[0].size).is_equal(Vector2(50, 100))
	assert_vector(out[0].pos).is_equal(Vector2(485, G + 4 - 100))

func test_missing_texture_is_skipped() -> void:
	var c := _cfg([{ "id": "izba", "tex": "not-yet", "h": 300, "x": 100 }])
	assert_int(OutpostDressing.build(c, "back", {}, G, _load).size()).is_equal(0)

func test_unless_hides_the_stand_in_once_the_structure_exists() -> void:
	var rows := [{ "id": "izba", "tex": "b", "h": 300, "x": 100 }, { "id": "loom", "tex": "a", "h": 100, "x": 100, "unless": "izba" }]
	var ids := OutpostDressing.build(_cfg(rows), "back", {}, G, _load).map(func(p: Dictionary) -> String: return p.id)
	assert_array(ids).contains_exactly(["izba"])

func test_unless_keeps_the_stand_in_while_the_structure_is_missing() -> void:
	var rows := [{ "id": "izba", "tex": "not-yet", "h": 300, "x": 100 }, { "id": "loom", "tex": "a", "h": 100, "x": 100, "unless": "izba" }]
	var ids := OutpostDressing.build(_cfg(rows), "back", {}, G, _load).map(func(p: Dictionary) -> String: return p.id)
	assert_array(ids).contains_exactly(["loom"])

func test_piece_of_an_unknown_station_is_skipped() -> void:
	var c := _cfg([{ "id": "x", "tex": "a", "h": 100, "at": "nobody" }])
	assert_int(OutpostDressing.build(c, "back", { "dolya": 560.0 }, G, _load).size()).is_equal(0)

func test_layers_split_the_pieces() -> void:
	var rows := [{ "id": "back1", "tex": "a", "x": 0 }, { "id": "front1", "tex": "a", "x": 0, "layer": "front" }]
	assert_str(String(OutpostDressing.build(_cfg(rows), "back", {}, G, _load)[0].id)).is_equal("back1")
	assert_str(String(OutpostDressing.build(_cfg(rows), "front", {}, G, _load)[0].id)).is_equal("front1")

func test_light_spot_follows_the_flip() -> void:
	# Arrange: box 50x100 centred on x 100, flame at 20 % from the left
	var row := { "id": "lamp", "tex": "a", "h": 100, "x": 100, "light": [[0.2, 0.5, 150]] }
	# Act
	var plain: Vector3 = OutpostDressing.build(_cfg([row]), "back", {}, G, _load)[0].light[0]
	row["flip"] = true
	var flipped: Vector3 = OutpostDressing.build(_cfg([row]), "back", {}, G, _load)[0].light[0]
	# Assert
	assert_vector(plain).is_equal(Vector3(85, G - 50, 150))
	assert_vector(flipped).is_equal(Vector3(115, G - 50, 150))

func test_every_piece_names_a_real_station_and_piece() -> void:
	var c := Tune.table("outpost")
	var ids: Array = []
	for row: Dictionary in c.pieces:
		ids.append(String(row.id))
	var st: Array = []
	for row: Dictionary in Base.station_rows():
		st.append(String(row.id))
	for row: Dictionary in c.pieces:
		if row.has("at"):
			assert_array(st).contains([String(row.at)])
		if row.has("unless"):
			assert_array(ids).contains([String(row.unless)])

func test_every_piece_texture_exists_or_is_an_ordered_structure() -> void:
	# The structures ordered from the PC (art-requests/outpost/ORDER.md) may be
	# missing until they land; every other piece and the floor must be there.
	var ordered := ["izba_pryakha", "kapishe_rod", "shalash_sova", "kuznitsa_potap", "lavka_ofenya"]
	var c := Tune.table("outpost")
	for row: Dictionary in c.pieces:
		if String(row.id) in ordered:
			continue
		assert_bool(ResourceLoader.exists(String(row.tex))).override_failure_message(String(row.tex)).is_true()
	assert_bool(ResourceLoader.exists(String(c.floor.deck))).is_true()
	assert_bool(ResourceLoader.exists(String(c.floor.earth))).is_true()
