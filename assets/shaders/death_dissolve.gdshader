// Death dissolve of an ordinary enemy (fix-plan P2-6): noise in the node's local
// space eats the body from `progress` 0 to 1, with a glowing ember edge. Set on
// the Enemy node; its drawings and sprites use it through use_parent_material.
// Unshaded so the edge glows in the dark; local space so it works on drawn
// primitives (no UV) as well as sprites. Works on every renderer.
shader_type canvas_item;
render_mode unshaded;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec4 edge_col : source_color = vec4(1.0, 0.7, 0.35, 1.0);
uniform float edge_w = 0.12;
uniform float scale = 0.09;

varying vec2 lpos;

void vertex() {
	lpos = VERTEX;
}

float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec4 c = COLOR;
	float n = 0.65 * vnoise(lpos * scale) + 0.35 * vnoise(lpos * scale * 2.7 + 7.0);
	// bottom burns last: a slight upward bias
	n = clamp(n + clamp(lpos.y * 0.002, -0.15, 0.15), 0.0, 1.0);
	float cut = progress * (1.0 + edge_w);
	if (n < cut - edge_w) {
		discard;
	}
	float e = 1.0 - smoothstep(cut - edge_w, cut, n);
	c.rgb = mix(c.rgb, edge_col.rgb * 1.4, e * step(0.001, progress));
	COLOR = c;
}
