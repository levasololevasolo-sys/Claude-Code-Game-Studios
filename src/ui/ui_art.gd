## Painted menu skin (approved art, tools/asset-pipeline/navart/ui.py):
## nine-patch styles from assets/art/ui/ui.json for buttons, panels and cards,
## plus the check box icons. Every getter returns null when the art is
## missing, so callers keep their plain look.
class_name UiArt
extends RefCounted

const META: String = "res://assets/art/ui/ui.json"
static var _meta: Dictionary = {}
static var _styles: Dictionary = {}

static func _row(name: String) -> Dictionary:
	if _meta.is_empty():
		var d: Variant = null
		if FileAccess.file_exists(META):
			d = JSON.parse_string(FileAccess.get_file_as_string(META))
		_meta = d if d is Dictionary else { "_": true }
	return _meta.get(name, {}) as Dictionary

## The texture of skin piece `name`, null when missing.
static func texture(name: String) -> Texture2D:
	var row := _row(name)
	var p := String(row.get("file", ""))
	return load(p) as Texture2D if p != "" and ResourceLoader.exists(p) else null

## Nine-patch style of `name` ("panel_big", "panel_card", "button_normal",
## "button_hover", "button_pressed"). The frame is drawn at its painted
## thickness; the content starts `scale` of the way into it, plus `pad` px.
## Null when missing.
static func style(name: String, scale: float = 0.5, pad: float = 0.0) -> StyleBoxTexture:
	var key := "%s/%s/%s" % [name, scale, pad]
	if _styles.has(key):
		return _styles[key]
	var tex := texture(name)
	var sb: StyleBoxTexture = null
	if tex:
		sb = StyleBoxTexture.new()
		sb.texture = tex
		var m: Array = _row(name).get("margin", [0, 0, 0, 0])
		sb.texture_margin_left = float(m[0])
		sb.texture_margin_top = float(m[1])
		sb.texture_margin_right = float(m[2])
		sb.texture_margin_bottom = float(m[3])
		sb.draw_center = name != "portrait_frame"  # a frame around a picture
		sb.content_margin_left = float(m[0]) * scale + pad
		sb.content_margin_right = float(m[2]) * scale + pad
		sb.content_margin_top = float(m[1]) * scale * 0.6 + pad
		sb.content_margin_bottom = float(m[3]) * scale * 0.6 + pad
	_styles[key] = sb
	return sb

## Draws skin piece `name` as a nine-patch filling `r` on canvas item `ci`
## (call from its _draw); false when the art is missing.
static func draw_panel(ci: CanvasItem, r: Rect2, name: String = "panel_card", mod: Color = Color.WHITE) -> bool:
	var sb := style(name)
	if sb == null:
		return false
	if mod != Color.WHITE:
		sb = sb.duplicate()
		sb.modulate_color = mod
	ci.draw_style_box(sb, r)
	return true

## Puts the painted buttons, panels and check boxes into `th`.
static func skin(th: Theme) -> void:
	var n := style("button_normal", 0.5, 6.0)
	if n == null:
		return
	for k in ["button_normal", "button_hover", "button_pressed"]:
		var b := style(k, 0.5, 6.0)
		b.content_margin_left = 58.0
		b.content_margin_right = 58.0
	th.set_stylebox("normal", "Button", n)
	th.set_stylebox("hover", "Button", style("button_hover", 0.5, 6.0))
	th.set_stylebox("pressed", "Button", style("button_pressed", 0.5, 6.0))
	th.set_stylebox("focus", "Button", style("button_hover", 0.5, 6.0))
	th.set_stylebox("hover_pressed", "Button", style("button_pressed", 0.5, 6.0))
	var dis: StyleBoxTexture = style("button_normal", 0.5, 6.0).duplicate()
	dis.modulate_color = Color(0.55, 0.55, 0.55, 0.8)
	th.set_stylebox("disabled", "Button", dis)
	th.set_color("font_color", "Button", Color("#f0e2c0"))
	th.set_color("font_hover_color", "Button", Color("#fff4d6"))
	th.set_color("font_focus_color", "Button", Color("#fff4d6"))
	th.set_color("font_pressed_color", "Button", Color("#ffffff"))
	th.set_color("font_outline_color", "Button", Color(0.08, 0.05, 0.03))
	th.set_constant("outline_size", "Button", 6)
	var p := style("panel_big", 0.5, 18.0)
	if p:
		th.set_stylebox("panel", "PanelContainer", p)
		th.set_stylebox("panel", "Panel", p)
	var on := texture("check_on")
	var off := texture("check_off")
	if on and off:
		for t in ["CheckBox", "CheckButton"]:
			th.set_icon("checked", t, on)
			th.set_icon("unchecked", t, off)
