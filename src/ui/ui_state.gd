## Screen-wide UI flags (ux-designer ТЗ UX-8). A static holder, not an autoload,
## so project.godot stays untouched: World._sync_hud() is the one writer (every
## modal screen — god choice, rune offer, run summary, artifact award, pause,
## the full map, base dialogue — opens through World.show_screen), and the
## world hint drawers (WeaponDrop, TrophyPickup, Door) and the HUD read it.
class_name UiState
extends RefCounted

## Alpha of the run HUD while a modal screen is open (UX-8).
const MODAL_HUD_ALPHA: float = 0.25
## Group of world nodes that draw pickup / door hints. World redraws the group
## when the flag flips, since a paused tree no longer redraws them by itself.
const HINT_GROUP: StringName = &"world_hints"

## True while any modal screen is open.
static var modal_open: bool = false

## True when world hints («взять: …», door plates, «E — взять») may draw now.
static func world_hints_on() -> bool:
	return not modal_open

## HUD alpha for `modal`: MODAL_HUD_ALPHA under a modal screen, else 1. Pure.
static func hud_alpha(modal: bool) -> float:
	return MODAL_HUD_ALPHA if modal else 1.0
