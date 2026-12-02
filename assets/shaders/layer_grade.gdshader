// Tonal hierarchy «quiet background, loud fighters» (overhaul plan А-2):
// background layers lose saturation and contrast so the fighters read first.
// sat: 1 = as painted, 0 = grey; contrast: 1 = as painted, toward `pivot`.
shader_type canvas_item;

uniform float sat = 0.7;
uniform float contrast = 0.6;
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

void fragment() {
	vec4 c = texture(TEXTURE, UV) * COLOR;
	c.rgb = band_shift(c.rgb);
	float l = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	vec3 g = mix(vec3(l), c.rgb, sat);
	g = mix(vec3(pivot), g, contrast);
	g = mix(g * bright * tint.rgb, haze_col.rgb, haze);
	COLOR = vec4(max(g, vec3(0.0)), c.a);
}
