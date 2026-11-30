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
// Colour multiplier per channel (a layer's grade "tint" [r, g, b]; may pass 1):
// lets the surface layers keep the painted hue under the night tint of the
// darkness and the ambient light (thread «фоны до уровня эталона»). 1 = as painted.
uniform vec3 tint = vec3(1.0);

void fragment() {
	vec4 c = texture(TEXTURE, UV) * COLOR;
	float l = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	vec3 g = mix(vec3(l), c.rgb, sat);
	g = mix(vec3(pivot), g, contrast);
	g = mix(g * bright * tint, haze_col.rgb, haze);
	COLOR = vec4(max(g, vec3(0.0)), c.a);
}
