## «Свет — это правило» (status/tz creative-director CD-3), what is left of it
## after the darkness was removed (owner 2026-11-30): the unseen-hit rule of the
## amulet's ward. The Flare's light wave, the «Глубина тьмы» steps and the night
## tint went with the darkness layer.
class_name LightRules
extends RefCounted

## CD-3: a hit is «unseen» when its source was outside light and not self-lit:
## shots always glow, a wind-up glows for its length plus the grace (`glow_t`),
## and a tick (a floor zone or a status) lands where the hero stands, in his own
## light, whatever lights its owner. Only a veiled enemy (Enemy.veiled_kind) can
## be outside light now.
static func unseen(kind: Hit.Kind, src_lit: bool, glow_t: float) -> bool:
	if kind == Hit.Kind.PROJECTILE or kind == Hit.Kind.TICK:
		return false
	return not src_lit and glow_t <= 0.0
