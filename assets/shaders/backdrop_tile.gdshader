// One tile of a painted backdrop layer (redesign-plan А-5 lite, Backdrop._variants).
// Purpose: break the visible repeat of the tex_list layers. A tile may be drawn
// mirrored; the art's feathered seam (its left `feather` share of the width,
// a smoothstep alpha ramp, tools/asset-pipeline/navart/layout.py) would then sit
// on the right, so the mirrored tile reflects its body over that strip and
// feathers its new left edge instead. Also applies the А-2 grade
// (same maths as layer_grade.gdshader) because the tile cannot use the layer's
// parent material and its own at once.
// Targets every renderer (Forward+, Mobile, gl_compatibility); budget: one
// texture sample, two when mirrored. The flip branch is on a uniform (uniform
// control flow, no per-pixel divergence).
shader_type canvas_item;

group_uniforms grade;
// 1 = as painted, 0 = grey.
uniform float sat = 1.0;
// 1 = as painted, toward `pivot` below 1.
uniform float contrast = 1.0;
uniform float pivot = 0.3;
// Brightness multiplier (look presets); 1 = as painted.
uniform float bright = 1.0;
// Atmospheric haze (look presets): the layer is lifted toward haze_col by haze
// (0 = none); the backdrop sets more haze on farther layers.
uniform vec4 haze_col : source_color = vec4(0.55, 0.55, 0.8, 1.0);
uniform float haze = 0.0;
// Colour multiply of the layer (time of day, TimeOfDay: a night layer warmed
// or cooled for day / dusk); white = as painted.
uniform vec4 tint : source_color = vec4(1.0);
// Hue shift of one hue band (time of day: night-blue foliage turned day-green
// until day art lands). Hues are 0..1; pixels within hue_w of hue_from move
// by hue_shift, weighted by their saturation. hue_shift 0 = off.
uniform float hue_from = 0.62;
uniform float hue_w = 0.12;
uniform float hue_shift = 0.0;

vec3 rgb2hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	float e = 1.0e-10;
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

vec3 hsv2rgb(vec3 c) {
	vec3 p = abs(fract(c.xxx + vec3(1.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);
	return c.z * mix(vec3(1.0), clamp(p - 1.0, 0.0, 1.0), c.y);
}

// The band hue shift (branch-free: a zero weight leaves the colour as is).
vec3 band_shift(vec3 rgb) {
	vec3 h = rgb2hsv(rgb);
	float dist = abs(fract(h.x - hue_from + 0.5) - 0.5);
	float w = (1.0 - smoothstep(hue_w * 0.5, hue_w, dist)) * smoothstep(0.08, 0.35, h.y);
	h.x = fract(h.x + hue_shift * w);
	return mix(rgb, hsv2rgb(h), step(0.0001, abs(hue_shift)));
}
group_uniforms tile;
// Draw this tile mirrored left-right.
uniform bool flip = false;
// Share of the texture width the art's left seam is feathered over (overlap px / width px).
uniform float feather : hint_range(0.0, 0.5) = 0.0;
// Share of the width over which the tile's right edge fades out (bug 19,
// location bugs 2026-12-08): art with see-through parts (mid / near layers)
// has trunks and ruins cut by its right border; where the next tile is clear
// at its left, that cut showed as a hard vertical line down the screen. The
// fade is 1 - t*t, so where both tiles are opaque the cross-fade loses at most
// ~13% alpha. 0 = off (opaque sky layers).
uniform float fade_right : hint_range(0.0, 0.5) = 0.0;

void fragment() {
	vec2 uv = UV;
	vec4 c;
	if (flip) {
		uv.x = 1.0 - UV.x;
		// The art's feathered seam now lies at the drawn right edge, under the
		// next tile's soft left edge. Its colour there is unreliable (near-zero
		// alpha keeps stray colour, and the stretched caps smear it into a
		// hard-edged block), so that strip shows the body reflected back across
		// the seam line. It stays opaque over the strip's first half, while the
		// next tile fades in over it, and fades out over the last half: the
		// layers behind show through at most ~8% anywhere in the seam (no pale
		// column), and no edge of this tile ends hard.
		vec2 suv = vec2(uv.x < feather ? 2.0 * feather - uv.x : uv.x, uv.y);
		c = texture(TEXTURE, suv);
		float new_ramp = feather > 0.0 ? smoothstep(0.0, feather, UV.x) : 1.0;
		float old_ramp = feather > 0.0 ? smoothstep(0.0, feather * 0.5, uv.x) : 1.0;
		c.a *= new_ramp * old_ramp;
	} else {
		c = texture(TEXTURE, uv);
		if (fade_right > 0.0) {
			float t = smoothstep(1.0 - fade_right, 1.0, UV.x);
			c.a *= 1.0 - t * t;
		}
	}
	c *= COLOR;
	c.rgb = band_shift(c.rgb);
	float l = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	vec3 g = mix(vec3(l), c.rgb, sat);
	g = mix(vec3(pivot), g, contrast);
	g = mix(g * bright * tint.rgb, haze_col.rgb, haze);
	COLOR = vec4(max(g, vec3(0.0)), c.a);
}
