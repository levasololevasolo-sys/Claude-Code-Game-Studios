// One tile of a painted backdrop layer (redesign-plan А-5 lite, Backdrop._variants).
// Purpose: break the visible repeat of the tex_list layers. A tile may be drawn
// mirrored; the art's feathered seam (its left `feather` share of the width,
// a smoothstep alpha ramp, tools/asset-pipeline/navart/layout.py) would then sit
// on the right, so the mirrored tile rebuilds its alpha from the first opaque
// column and feathers its new left edge instead. Also applies the А-2 grade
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
group_uniforms tile;
// Draw this tile mirrored left-right.
uniform bool flip = false;
// Share of the texture width the art's left seam is feathered over (overlap px / width px).
uniform float feather : hint_range(0.0, 0.5) = 0.0;

void fragment() {
	vec2 uv = UV;
	vec4 c;
	if (flip) {
		uv.x = 1.0 - UV.x;
		c = texture(TEXTURE, uv);
		// Alpha of the same row just past the art's feather = the tile's own mask.
		float body_a = texture(TEXTURE, vec2(max(uv.x, feather), uv.y)).a;
		float new_ramp = feather > 0.0 ? smoothstep(0.0, feather, UV.x) : 1.0;
		c.a = body_a * new_ramp;
	} else {
		c = texture(TEXTURE, uv);
	}
	c *= COLOR;
	float l = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	vec3 g = mix(vec3(l), c.rgb, sat);
	g = mix(vec3(pivot), g, contrast);
	g = mix(g * bright, haze_col.rgb, haze);
	COLOR = vec4(max(g, vec3(0.0)), c.a);
}
