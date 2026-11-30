// Sun shafts over the far backdrop layers (owner 2026-11-30: day locations, the
// forest «day with sun shafts through the canopy»). Author: «Убрать тьму» task.
// A full-view quad (SunRays) draws soft additive light beams fanning down from
// a sun point above the view; each beam's brightness drifts slowly. Targets
// every renderer (Forward+, Mobile, gl_compatibility); budget: no texture
// samples, a handful of sin() per pixel, no branches.
shader_type canvas_item;
render_mode blend_add, unshaded;

group_uniforms beams;
// Beam colour; alpha = overall strength.
uniform vec4 ray_col : source_color = vec4(1.0, 0.94, 0.7, 0.35);
// Sun point in the quad's UV (x 0..1 across, y < 0 = above the view).
uniform vec2 origin = vec2(0.3, -0.25);
// Number of beams across the fan (angular frequency).
uniform float count : hint_range(2.0, 40.0) = 11.0;
// Sharpness of a beam edge: higher = thinner, crisper beams.
uniform float sharp : hint_range(0.5, 8.0) = 2.6;
// Share of the view height over which the beams fade out downward.
uniform float reach : hint_range(0.1, 1.5) = 0.85;
// Drift speed of the beams' brightness, radians per second.
uniform float drift = 0.25;
group_uniforms fade;
// 0..1 fade of the whole effect (SunRays: surface rooms only).
uniform float k : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec2 d = UV - origin;
	// Angle of this pixel around the sun point: beams are stripes in angle.
	float a = atan(d.x, d.y);
	// Two detuned stripe patterns give uneven beam widths; TIME makes them breathe.
	float s1 = 0.5 + 0.5 * sin(a * count + TIME * drift);
	float s2 = 0.5 + 0.5 * sin(a * count * 1.73 - TIME * drift * 0.7 + 1.3);
	float beam = pow(s1 * s2, sharp);
	// Fade with distance from the sun and toward the bottom of the reach.
	float fall = 1.0 - smoothstep(0.0, reach, UV.y);
	float near_sun = 1.0 - smoothstep(0.0, 1.6, length(d));
	COLOR = vec4(ray_col.rgb, 1.0) * beam * fall * near_sun * ray_col.a * k;
}
