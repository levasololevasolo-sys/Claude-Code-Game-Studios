## StationMarks (redesign-plan И-8): «⟡» when a station sells something the
## hero can afford now, «!» for a new line.
extends GdUnitTestSuite

const BASE := {
	"amulets": { "ring": {}, "beam": { "embers": 50 } },
	"kapishe": { "reroll": { "prices": [60, 250] } },
}

func test_amulet_affordable_only_with_embers() -> void:
	var m := MetaState.new()
	m.embers = 10
	assert_bool(StationMarks.affordable("amulet", m, BASE, {})).is_false()
	m.embers = 50
	assert_bool(StationMarks.affordable("amulet", m, BASE, {})).is_true()

func test_owned_amulet_is_not_offered() -> void:
	var m := MetaState.new()
	m.embers = 500
	m.lanterns["beam"] = true
	assert_bool(StationMarks.affordable("amulet", m, BASE, {})).is_false()

func test_kapishe_level_and_top() -> void:
	var m := MetaState.new()
	m.embers = 60
	assert_bool(StationMarks.affordable("kapishe", m, BASE, {})).is_true()
	m.up["reroll"] = 2
	assert_bool(StationMarks.affordable("kapishe", m, BASE, {})).is_false()

func test_talk_station_never_affords() -> void:
	var m := MetaState.new()
	m.embers = 9999
	assert_bool(StationMarks.affordable("talk", m, BASE, {})).is_false()
	assert_bool(StationMarks.affordable("gate", null, BASE, {})).is_false()

func test_marks_order() -> void:
	assert_array(StationMarks.marks(true, true)).is_equal(["news", "afford"])
	assert_array(StationMarks.marks(false, true)).is_equal(["afford"])
	assert_array(StationMarks.marks(false, false)).is_empty()
