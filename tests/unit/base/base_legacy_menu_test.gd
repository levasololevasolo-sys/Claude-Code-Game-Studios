## Застава menus of the Родовое древо and the Пророк's «Виток Нави» list, and
## the run summary's виток / Жар-цвет lines (navi-legacy §3.1, §3.5, §8 AC 1, 6).
extends GdUnitTestSuite

func _meta(mx: int, pick: int, wins: int = 1) -> MetaState:
	var m := MetaState.new()
	m.wins = wins
	m.embers = 5000
	m.extra[Navi.SAVE_KEY] = { "max": mx, "pick": pick }
	m.extra[Legacy.SAVE_KEY] = { "fern": 12, "ranks": {}, "off": {}, "clears": {}, "heir": [] }
	return m

func _oak() -> Dictionary:
	for row: Dictionary in Base.station_rows():
		if String(row.get("kind", "")) == "legacy":
			return row
	return {}

func test_tree_station_needs_a_first_win() -> void:
	var oak := _oak()
	assert_bool(oak.is_empty()).is_false()
	assert_bool(Base.station_open(oak, MetaState.new())).is_false()
	assert_bool(Base.station_open(oak, _meta(1, 1))).is_true()

func test_branch_rows_list_four_branches() -> void:
	var rows := Base.legacy_branch_rows(_meta(1, 1), Legacy.table())
	assert_int(rows.size()).is_equal(4)
	assert_str(String(rows[0].text)).is_equal("Корни")

func test_locked_node_row_names_its_vitok() -> void:
	var t := Legacy.table()
	var rows := Base.legacy_node_rows(_meta(1, 1), t, Legacy.branch_nodes("roots", t))
	var spring: Dictionary = rows[3]  # «Живая вода», rank 1 at виток 3
	assert_bool(bool(spring.enabled)).is_false()
	assert_str(String(spring.note)).is_equal("откроется на витке 3")
	var sap: Dictionary = rows[0]
	assert_bool(bool(sap.enabled)).is_true()
	assert_str(String(sap.text)).contains("○○○")
	assert_int((sap.price as Array).size()).is_equal(2)

func test_off_node_row_is_marked() -> void:
	var t := Legacy.table()
	var m := _meta(1, 1)
	Legacy.buy(m, "root_hp", t)
	Legacy.toggle(m, "root_hp")
	var rows := Base.legacy_node_rows(m, t, Legacy.branch_nodes("roots", t))
	assert_str(String(rows[0].text)).contains("●○○")
	assert_str(String(rows[0].text)).contains("погашен")

func test_navi_rows_list_opened_vitki_and_mark_pick() -> void:
	var nt := Navi.table()
	var rows := Base.navi_rows(_meta(3, 2), nt)
	assert_int(rows.size()).is_equal(5)
	assert_bool(bool(rows[4].enabled)).is_false()
	assert_str(String(rows[2].text)).starts_with("●")
	assert_str(String(rows[1].sub)).is_equal(String(Navi.law_of(1, nt).desc))
	assert_str(Base.navi_next(_meta(3, 2), nt)).contains(String(Navi.law_of(4, nt).name))

func test_summary_win_line_names_the_opened_vitok() -> void:
	var nt := Navi.table()
	var s := { "outcome": "win", "navi_before": 0, "navi_max_before": 0, "navi_max_after": 1,
		"fern": { "boss": 0, "win": 2, "first": 10, "fern": 12, "embers": 0, "overflow": 0 } }
	var ls := RunSummaryScreen.legacy_lines(s, nt, Legacy.table())
	assert_str(ls[0]).is_equal("Открыт виток 1: %s —" % Navi.law_of(1, nt).name)
	assert_str(ls[1]).is_equal("   " + String(Navi.law_of(1, nt).desc))
	assert_str(ls[2]).contains("+12")

func test_summary_death_on_vitok_zero_has_no_lines() -> void:
	var s := { "outcome": "dead", "navi_before": 0, "navi_max_before": 0, "navi_max_after": 0,
		"fern": { "boss": 0, "win": 0, "first": 0, "fern": 0, "embers": 0, "overflow": 0 } }
	assert_int(RunSummaryScreen.legacy_lines(s, Navi.table(), Legacy.table()).size()).is_equal(0)
