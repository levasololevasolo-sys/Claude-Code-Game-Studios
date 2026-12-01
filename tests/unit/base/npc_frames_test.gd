## Н3: every outpost NPC plays its own painted sheets (npc_frames.py), Морена
## included: no NPC borrows another's sheets under a tint any more.
extends GdUnitTestSuite

const NPCS := ["dolya", "potap", "sova", "bayun", "chur", "ofenya", "morena"]

func test_each_outpost_npc_plays_its_own_sheets() -> void:
	var reg: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/art/sprites/npc_drawn/npc_drawn.json"))
	for id: String in NPCS:
		var row: Dictionary = (reg.npcs as Dictionary)[id]
		assert_bool(row.has("tint")).override_failure_message("%s is still tinted" % id).is_false()
		for anim: String in ["idle", "talk", "react"]:
			var sheet := String(((row.anims as Dictionary)[anim] as Dictionary).sheet)
			assert_str(sheet).starts_with("%s/%s_" % [id, id])
			assert_bool(ResourceLoader.exists("res://assets/art/sprites/npc_drawn/" + sheet)).is_true()
