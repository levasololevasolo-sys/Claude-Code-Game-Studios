## Global signal bus (architecture.md §4). Declarations only: no logic, no state.
## Signals are past tense. Typed loosely (Node2D, RefCounted) because the core
## layer must not know the combat or enemy classes. Autoload name: Events.
extends Node

## An enemy's hp reached 0. `enemy` is an Enemy, `hit` the Hit that killed it.
@warning_ignore("unused_signal")
signal enemy_killed(enemy: Node2D, hit: RefCounted)
## The hero lost `amount` hp to `hit` (shield-absorbed damage is not counted).
@warning_ignore("unused_signal")
signal player_hurt(amount: float, hit: RefCounted)
## The hero released a Flare: amulet shape id, power P (amulet-and-flare §3.3).
@warning_ignore("unused_signal")
signal flare_fired(shape: String, power: float)
## The hero took a rune (gods-and-runes §3.2). `replaced` = id it pushed out of
## its slot ("" if none). HUD, sound, save listen.
@warning_ignore("unused_signal")
signal rune_taken(id: String, slot: String, replaced: String)
## The hero did a move with no gameplay signal of its own (sound listens):
## &"swing" (power = combo step), &"roll", &"dash", &"jump", &"land" (power =
## landing weight 0.2-1), &"pogo", &"ground_slam".
@warning_ignore("unused_signal")
signal hero_acted(action: StringName, power: float)
## An enemy lost `limb` ("arm" / "head") to the hero's blow (limb-zones §3;
## the first-run lessons listen). `enemy` is an Enemy.
@warning_ignore("unused_signal")
signal limb_cut(enemy: Node2D, limb: String)

## A broken (Надлом) enemy was killed: the Добивание (overhaul plan Б-1).
@warning_ignore("unused_signal")
signal break_finished(enemy: Node2D)

## A story beat happened in a fight (StoryRules run events the director keeps
## in RunState.story_ev): `event` id, e.g. "koschei_fled" (Кощей outlived the
## chain of phase 2 three times, narrative N-4 option Б).
@warning_ignore("unused_signal")
signal story_beat(event: String)

## A spend at the base was made (Тема 3 / analytics AN-01 `pick`): `what` is the
## kind ("armor", "weapon", "forge", "kapishe", "offering", "road_pack",
## "trade", "ransom", "thread"), `offered` the ids the menu showed, `taken` the
## id picked, `price` what left the bank {embers: n, res: {id: n}} (net of any
## refund). The game logic never listens; the event log (packet 6) writes it.
@warning_ignore("unused_signal")
signal picked(what: String, offered: Array, taken: String, price: Dictionary)
