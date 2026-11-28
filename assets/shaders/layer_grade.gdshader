// Tonal hierarchy «quiet background, loud fighters» (overhaul plan А-2):
// background layers lose saturation and contrast so the fighters read first.
// sat: 1 = as painted, 0 = grey; contrast: 1 = as painted, toward `pivot`.
shader_type canvas_item;

uniform float sat = 0.7;
uniform float contrast = 0.6;
uniform float pivot = 0.3;

void fragment() {
	vec4 c = texture(TEXTURE, UV) * COLOR;
	float l = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	vec3 g = mix(vec3(l), c.rgb, sat);
	g = mix(vec3(pivot), g, contrast);
	COLOR = vec4(max(g, vec3(0.0)), c.a);
}
