## BossSheets.fallback: a form with partial art keeps drawing sheets
## (design/gdd/boss-fights.md §3.0, art import w4).
extends GdUnitTestSuite


## Sheets of form "f" with the given anims present (textures stubbed).
func _sheets(anims: Array) -> BossSheets:
	var s := BossSheets.new()
	var rows := {}
	for a: String in anims:
		rows[a] = { "frames": 1 }
		s._tex["f_" + a] = PlaceholderTexture2D.new()
	s.meta = { "forms": { "f": { "anims": rows } } }
	return s


func test_fallback_present_anim_is_kept() -> void:
	assert_str(_sheets(["idle", "bite"]).fallback("f", "bite")).is_equal("bite")


func test_fallback_windup_without_sheet_uses_strike() -> void:
	assert_str(_sheets(["idle", "bite"]).fallback("f", "bite_w")).is_equal("bite")


func test_fallback_strike_without_sheet_uses_windup() -> void:
	assert_str(_sheets(["idle", "stomp_w"]).fallback("f", "stomp")).is_equal("stomp_w")


func test_fallback_unknown_anim_uses_idle() -> void:
	assert_str(_sheets(["idle"]).fallback("f", "down")).is_equal("idle")


func test_fallback_form_without_idle_returns_anim() -> void:
	assert_str(_sheets(["bite"]).fallback("f", "down")).is_equal("down")
