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
// Colour multiplier per channel (a layer's grade "tint" [r, g, b]; may pass 1):
// lets the surface layers keep the painted hue under the night tint of the
// darkness and the ambient light (thread «фоны до уровня эталона»). 1 = as painted.
uniform vec3 tint = vec3(1.0);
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
	}
	c *= COLOR;
	float l = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	vec3 g = mix(vec3(l), c.rgb, sat);
	g = mix(vec3(pivot), g, contrast);
	g = mix(g * bright * tint, haze_col.rgb, haze);
	COLOR = vec4(max(g, vec3(0.0)), c.a);
}
