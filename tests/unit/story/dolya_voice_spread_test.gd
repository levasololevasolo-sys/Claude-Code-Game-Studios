## r4 ТЗ-WR-02: the thread stays the Spinner's main image but does not eat her
## whole voice, and lower-case «нитка» (a thread) no longer stands where the
## hero «Нитка» could be meant.
extends GdUnitTestSuite

const DATA := "res://assets/data/"
const NEW_IDS := ["dolya_amb_15", "dolya_amb_16", "dolya_amb_17", "dolya_amb_18", "dolya_amb_19", "dolya_amb_20",
	"dolya_amb_21", "dolya_amb_22", "dolya_amb_23", "dolya_amb_24", "dolya_amb_25", "dolya_amb_26"]

func _json(f: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(DATA + f))

## A word of the нить / нитка family starting at a word start («помнит» does not count).
func _thread_re() -> RegEx:
	var re := RegEx.new()
	re.compile("(^|[^а-яёА-ЯЁ])[нН]ит(ь|и|ью|ей|ям|ями|ях|к)")
	return re

func test_thread_share_of_dolya_lines_is_at_most_half() -> void:
	var re := _thread_re()
	var n := 0
	var hit := 0
	for l: Dictionary in (_json("dialogue.json") as Dictionary).get("lines", []):
		if String(l.get("npc", "")) != "dolya":
			continue
		n += 1
		if re.search(String(l.get("ru", ""))) != null:
			hit += 1
	assert_int(n).is_greater(0)
	assert_float(float(hit) / float(n)).override_failure_message("%d of %d Spinner lines speak of the thread" % [hit, n]).is_less_equal(0.5)

func test_twelve_new_ambient_lines_split_around_the_first_win() -> void:
	var by_id: Dictionary = {}
	for l: Dictionary in (_json("dialogue.json") as Dictionary).get("lines", []):
		by_id[String(l.get("id", ""))] = l
	var before := 0
	var after := 0
	var re := _thread_re()
	for id: String in NEW_IDS:
		assert_bool(by_id.has(id)).override_failure_message("missing %s" % id).is_true()
		var l: Dictionary = by_id.get(id, {})
		var ru := String(l.get("ru", ""))
		assert_int(ru.length()).is_less_equal(90)
		assert_object(re.search(ru)).is_null()
		var w: Dictionary = l.get("when", {})
		assert_str(String(w.get("event", ""))).is_equal("ambient")
		assert_int(int(w.get("every", 0))).is_equal(9)
		if "won_1" in (w.get("flags_none", []) as Array):
			before += 1
		if "won_1" in (w.get("flags_all", []) as Array):
			after += 1
	assert_int(before).is_equal(6)
	assert_int(after).is_equal(6)

func test_no_lower_case_nitka_in_barks_and_bayun() -> void:
	for f: String in ["barks.json", "bayun.json"]:
		var t := FileAccess.get_file_as_string(DATA + f)
		assert_bool(t.contains("нитк")).override_failure_message("%s still says «нитка»" % f).is_false()

func test_new_lines_have_english() -> void:
	var csv := FileAccess.get_file_as_string("res://assets/l10n/strings.csv")
	for id: String in NEW_IDS:
		var key := "\"DLG_%s\"," % id.to_upper()
		var at := csv.find(key)
		assert_int(at).override_failure_message("no strings.csv row for %s" % id).is_greater_equal(0)
		var line := csv.substr(at, csv.find("\n", at) - at)
		assert_bool(line.contains("\",\"\",")).override_failure_message("%s has no English" % id).is_false()
