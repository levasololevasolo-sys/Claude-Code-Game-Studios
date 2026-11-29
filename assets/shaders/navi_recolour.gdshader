// Placeholder look of a Витки Нави kind drawn on its base kind's sheets
// (navi-turns.md §3.4, src/enemies/navi_kind_look.gd): the luminance of the
// painted frame is remapped onto the kind's own ramp body (shadow) -> body ->
// accent (lights); the ink outline stays ink, and the glowing pixels (bright and
// saturated: eyes, embers) take the kind's eye colour. The node's modulate (hit
// flash, wind-up tint) still multiplies the result. Unshaded, 1 tap per pixel;
// Forward+, Mobile and gl_compatibility.
shader_type canvas_item;
render_mode unshaded;

uniform vec4 body : source_color = vec4(0.3, 0.3, 0.3, 1.0);
uniform vec4 accent : source_color = vec4(0.6, 0.6, 0.6, 1.0);
uniform vec4 eye : source_color = vec4(1.0, 0.85, 0.4, 1.0);
uniform vec4 ink : source_color = vec4(0.06, 0.06, 0.08, 1.0);
// 0..1: how much of the base sheet's own colour is replaced.
uniform float strength = 0.85;
// Darkens the tones before the ramp (enemies.json look.tone): a pale base sheet
// (the snow wolf) under a dark kind (Ырка) keeps the body colour, not the accent.
uniform float tone = 0.0;

varying vec4 vmod;

void vertex() {
	vmod = COLOR;
}

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float l = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	float hi = max(c.r, max(c.g, c.b));
	float sat = hi - min(c.r, min(c.g, c.b));
	vec3 shadow = body.rgb * 0.55;
	float k = clamp((l - 0.12) / 0.75 - tone, 0.0, 1.0);
	// ramp without branches: shadow -> body over the lower half of the tones,
	// body -> accent only in the top highlights, so the body colour leads
	vec3 col = mix(shadow, body.rgb, smoothstep(0.0, 0.5, k));
	col = mix(col, accent.rgb, smoothstep(0.72, 1.0, k));
	col = mix(ink.rgb, col, smoothstep(0.05, 0.14, l));
	col = mix(col, eye.rgb, smoothstep(0.35, 0.55, sat) * smoothstep(0.6, 0.85, hi));
	col = mix(c.rgb, col, strength);
	COLOR = vec4(col, c.a) * vmod;
}
