## Main menu art (cloud order У1): the painted logo «CHUR: Last Light of Nav» and
## the key art are shipped and the menu shows them instead of the title text.
extends GdUnitTestSuite

const MenuScript := preload("res://src/ui/main_menu.gd")

func test_logo_and_keyart_are_shipped() -> void:
	assert_bool(ResourceLoader.exists(MenuScript.LOGO)).is_true()
	assert_bool(ResourceLoader.exists(MenuScript.KEYART)).is_true()
	var logo := load(MenuScript.LOGO) as Texture2D
	assert_float(float(logo.get_width()) / float(logo.get_height())).is_equal_approx(MenuScript.LOGO_SIZE.x / MenuScript.LOGO_SIZE.y, 0.05)

func test_menu_shows_the_painted_logo() -> void:
	var m: Control = auto_free(MenuScript.new())
	m.summary_of = func(_i: int) -> Dictionary: return {}
	m.last = 0
	add_child(m)
	var logo := m.get_node_or_null("Logo")
	assert_object(logo).is_instanceof(TextureRect)
	assert_bool((logo as TextureRect).texture != null).is_true()
