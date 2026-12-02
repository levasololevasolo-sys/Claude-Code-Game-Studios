## Redesign И-3: after a run of deaths Пряха Доля herself offers «Нить Мокоши»
## (switching to the gentler difficulty level, design/gdd/difficulty.md §3.5)
## instead of a difficulty screen on the first launch. Pure rules; Base shows
## the box. Data: assets/data/difficulty.json "mokosh_offer".
## Save field: meta.story.mokosh_asked = the death streak at the last offer
## (0 = none in this streak).
class_name MokoshOffer
extends RefCounted

## True when Доля should offer the thread on this base visit: `streak` deaths in
## a row reached `threshold`, the player is not already on `level`, and since
## the last offer (`asked`, the streak then) another `threshold` deaths passed.
static func should_offer(streak: int, asked: int, difficulty: String, level: String, threshold: int) -> bool:
	if threshold <= 0 or streak < threshold or difficulty == level:
		return false
	return asked <= 0 or streak >= asked + threshold

## The stored marker after this visit: a broken streak (lower than the marker)
## clears it, an offer stores the streak.
static func marker_after(streak: int, asked: int, offered: bool) -> int:
	if offered:
		return streak
	return 0 if streak < asked else asked

## The offer row of `t` (the difficulty table) with defaults filled in.
static func row(t: Dictionary) -> Dictionary:
	var r: Dictionary = { "streak": 3, "level": "skazka", "delay": 0.8, "ru": "", "options": ["Да", "Нет"] }
	r.merge(t.get("mokosh_offer", {}) as Dictionary, true)
	return r
