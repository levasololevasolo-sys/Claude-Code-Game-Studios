## The film direction of a boss finisher (user request 2026-12-01: «сцены
## добивания вообще не доработаны»). BossFinisher plays the boss's own story
## (the folk weapon, the blow, the boss's own way of coming apart); this adds
## the direction every scene shares, tuned per boss by the row's "cine" block
## over defaults.cine in assets/data/finishers.json:
##   - slow motion on the wind-up: the scene clock runs at `slow` for `pre` s
##     before each blow, so the hero's raise and thrust frames are seen;
##   - the camera leans from the hero to the blow (`focus`) and pushes in to
##     `zoom_strike` over the wind-up, punches in on the blow, eases back after;
##   - the blow: a short white core, then a flash in the boss's colour
##     (scaled by the player's flash setting), speed lines into the point of
##     the blow during the wind-up, a darkening vignette;
##   - the boss reacts: flashes white, recoils (leans back `recoil_deg`) and
##     shudders;
##   - the boss comes apart in its own style: a dissolve shader on the boss
##     and everything it draws (noise mixed with a sweep along `dir`, a lit
##     edge in `edge`), while bits of `emit_kind` (ember, drop, dust, flake,
##     leaf, chip) leave the dissolving body;
##   - sound: a whoosh on the wind-up (`windup_sfx`), a low boom under the
##     blow (`boom_sfx`), the dissolve's own sound (`dissolve_sfx`).
## Pure rules are static (tests/unit/enemies/finisher_cine_test.gd).
class_name FinisherCine
extends RefCounted

## The dissolve shader: world-space noise (one pattern across the boss's
## sprites and drawings), a sweep along `dir` over the body, a lit edge.
const DISSOLVE_CODE: String = """
shader_type canvas_item;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec4 edge_color : source_color = vec4(1.0, 0.7, 0.3, 1.0);
uniform float edge_w = 0.1;
uniform vec2 dir = vec2(0.0, -1.0);
uniform float dir_mix = 0.45;
uniform vec2 origin = vec2(0.0);
uniform float size = 200.0;
uniform float cell = 7.0;
uniform float flash = 0.0;
varying vec2 wpos;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}
float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
void fragment() {
	// COLOR already holds the texture times the modulate (Godot 4): sampling
	// TEXTURE again squared it and turned the boss dark (film 2026-12-01).
	vec4 c = COLOR;
	c.rgb = mix(c.rgb, vec3(1.0), clamp(flash, 0.0, 1.0));
	if (progress > 0.0) {
		float n = vnoise(wpos / cell) * 0.6 + vnoise(wpos / (cell * 4.0)) * 0.4;
		float g = clamp(dot((wpos - origin) / max(size, 1.0), normalize(dir)) + 0.5, 0.0, 1.0);
		float v = mix(n, g, dir_mix);
		float th = progress * (1.0 + edge_w);
		if (v < th - edge_w) {
			discard;
		}
		float e = 1.0 - smoothstep(th - edge_w, th, v);
		c.rgb = mix(c.rgb, edge_color.rgb * 1.5, e);
	}
	COLOR = c;
}
"""

static var _shader: Shader

## The "cine" value `key`: the boss's own over the defaults, else `fallback`.
## Pure on `row` (row_for keeps both: "cine" own, "cine_defaults").
static func val(row: Dictionary, key: String, fallback: Variant) -> Variant:
	var own: Dictionary = row.get("cine", {})
	if own.has(key):
		return own[key]
	var d: Dictionary = row.get("cine_defaults", {})
	return d.get(key, fallback)

## Times of the blows (beats strike, strike2, …), earliest first. Pure.
static func strike_times(beats: Dictionary) -> Array[float]:
	var out: Array[float] = []
	for k: String in beats:
		if k.begins_with("strike"):
			out.append(float(beats[k]))
	out.sort()
	return out

## Scene clock speed at scene time `at`: `slow` for `pre` s before each blow,
## 1 elsewhere (the wind-up is seen; everything after the blow runs at speed). Pure.
static func warp(at: float, strikes: Array[float], pre: float, slow: float) -> float:
	for s in strikes:
		if at >= s - pre and at < s:
			return clampf(slow, 0.05, 1.0)
	return 1.0

## 0..1 ease of the wind-up push: rises over the `pre` s before the first
## blow, holds through the blows and `hold` s after the burst, falls back over
## `back` s. Pure.
static func push_k(at: float, first_strike: float, pre: float, burst: float, hold: float, back: float) -> float:
	var k := 0.0
	if at >= first_strike - pre:
		k = clampf((at - (first_strike - pre)) / maxf(pre, 0.01), 0.0, 1.0)
	if at > burst + hold:
		k = minf(k, 1.0 - clampf((at - burst - hold) / maxf(back, 0.01), 0.0, 1.0))
	return k * k * (3.0 - 2.0 * k)

## The camera zoom factor: `base` (the scene's zoom curve) raised toward
## `zoom_strike` by the push, and a `punch` share for 0.35 s after a blow. Pure.
static func zoom(base: float, zoom_base: float, zoom_strike: float, push: float, since_blow: float, punch: float) -> float:
	var z := base * lerpf(1.0, zoom_strike / maxf(zoom_base, 0.01), push)
	var pk := clampf(1.0 - since_blow / 0.35, 0.0, 1.0)
	return z * (1.0 + punch * pk * pk)

## Flash alpha `since` s after a blow: a white core for `core` s, then the
## colour flash fading over `time` s. Returns Vector2(white, colour). Pure.
static func flash_at(since: float, core: float, time: float, strength: float) -> Vector2:
	if since < 0.0:
		return Vector2.ZERO
	var w := strength * clampf(1.0 - since / maxf(core, 0.001), 0.0, 1.0)
	var c := strength * clampf(1.0 - since / maxf(time, 0.001), 0.0, 1.0)
	return Vector2(w, c * c)

## The boss's reaction `since` s after a blow: Vector3(lean 0..1, shudder
## -1..1, white flash 0..1). Lean snaps in and settles back over `time`. Pure.
static func recoil(since: float, time: float) -> Vector3:
	if since < 0.0 or since > time:
		return Vector3.ZERO
	var k := since / maxf(time, 0.01)
	var lean := sin(clampf(since / 0.06, 0.0, 1.0) * PI * 0.5) * (1.0 - k) * (1.0 - k)
	var shud := sin(since * 70.0) * (1.0 - k)
	var white := clampf(1.0 - since / 0.12, 0.0, 1.0)
	return Vector3(lean, shud, white)

## Dissolve progress at `at`: 0 until the burst, 1 after `time` s. Pure.
static func dissolve_k(at: float, burst: float, time: float) -> float:
	if at <= burst:
		return 0.0
	var k := clampf((at - burst) / maxf(time, 0.01), 0.0, 1.0)
	return k * (2.0 - k)

## A dissolve material for a boss, centred on `origin`, `size` px tall.
static func dissolve_material(row: Dictionary, origin: Vector2, size: float) -> ShaderMaterial:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = DISSOLVE_CODE
	var m := ShaderMaterial.new()
	m.shader = _shader
	var d: Array = val(row, "dir", [0, -1])
	m.set_shader_parameter("dir", Vector2(float(d[0]), float(d[1])))
	m.set_shader_parameter("dir_mix", float(val(row, "dir_mix", 0.45)))
	m.set_shader_parameter("edge_w", float(val(row, "edge_w", 0.1)))
	m.set_shader_parameter("edge_color", Color(String(val(row, "edge", "#ffd27a"))))
	m.set_shader_parameter("cell", float(val(row, "cell", 7.0)))
	m.set_shader_parameter("origin", origin)
	m.set_shader_parameter("size", size)
	m.set_shader_parameter("progress", 0.0)
	m.set_shader_parameter("flash", 0.0)
	return m

## Puts `m` on `root` and makes every CanvasItem under it without a material
## of its own use it (the boss's sprites, sheets and drawings dissolve as one).
## Returns the ones with their own material (the rim-light copy over the room
## layer, CD-3): they keep it, and the caller fades them out with the dissolve
## (put on the dissolve they turned the boss dark, film 2026-12-01).
static func wear(root: CanvasItem, m: ShaderMaterial) -> Array[CanvasItem]:
	root.material = m
	var own: Array[CanvasItem] = []
	for n in root.find_children("*", "CanvasItem", true, false):
		var ci := n as CanvasItem
		if ci.material == null:
			ci.use_parent_material = true
		else:
			own.append(ci)
	return own
