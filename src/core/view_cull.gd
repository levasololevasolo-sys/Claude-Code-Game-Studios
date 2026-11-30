## Screen culling for nodes that redraw every frame (180 FPS work, QA-07):
## Godot calls _draw for every queue_redraw, on screen or not, so props and
## decor of a 50-room level redrawing each frame cost script time for nothing.
class_name ViewCull
extends RefCounted

## The viewport's visible area in `ci`'s local space, grown by `pad` px of
## that space. Outside a tree: an endless rect (tests draw everything).
static func view_rect(ci: CanvasItem, pad: float) -> Rect2:
	if ci == null or not ci.is_inside_tree():
		return Rect2(-1.0e9, -1.0e9, 2.0e9, 2.0e9)
	var inv := ci.get_global_transform_with_canvas().affine_inverse()
	return (inv * ci.get_viewport_rect()).grow(pad)

## True when local rect `r` of `ci` is within `pad` px of the screen.
static func near(ci: CanvasItem, r: Rect2, pad: float) -> bool:
	return view_rect(ci, pad).intersects(r)
