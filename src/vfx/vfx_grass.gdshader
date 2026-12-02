// Grass blades of VfxGrass built on the GPU (fix-plan P1-17): one MultiMesh
// instance per blade, the tuft's lean read from a float texture the CPU spring
// writes each frame. Replaces rebuilding a triangle soup in GDScript per frame.
// Mesh: VERTEX.x = part (0 lower quad, 1 upper quad, 2 head), UV = (point, side)
// for the quads, the unit circle for the head.
// INSTANCE_CUSTOM = (root x, root y, floor(height*10) + seed, tuft index; < 0 = with a head).
shader_type canvas_item;

uniform sampler2D lean_tex : filter_nearest;
uniform int lean_w = 1024;
uniform vec4 tip_col : source_color = vec4(0.5, 0.6, 0.5, 1.0);
uniform vec4 head_col : source_color = vec4(0.2, 0.15, 0.1, 1.0);

void vertex() {
	vec2 root = INSTANCE_CUSTOM.xy;
	float bh = floor(INSTANCE_CUSTOM.z) * 0.1;
	float hb = fract(INSTANCE_CUSTOM.z);
	float idx = INSTANCE_CUSTOM.w;
	bool has_head = idx < 0.0;
	if (has_head) {
		idx = -idx - 1.0;
	}
	int ii = int(idx + 0.5);
	float a = texelFetch(lean_tex, ivec2(ii % lean_w, ii / lean_w), 0).r;
	float lean = a * (0.75 + 0.5 * hb) + (hb - 0.5) * 0.5;
	vec2 d1 = vec2(sin(lean * 0.4), -cos(lean * 0.4));
	vec2 d2 = vec2(sin(lean), -cos(lean));
	vec2 mid = root + d1 * bh * 0.5;
	vec2 top = mid + d2 * bh * 0.5;
	vec2 p = top;
	if (VERTEX.x < 0.5) {
		p = (UV.x < 0.5 ? root : mid) + vec2(-d1.y, d1.x) * 1.1 * UV.y;
	} else if (VERTEX.x < 1.5) {
		p = (UV.x < 1.5 ? mid : top) + vec2(-d2.y, d2.x) * 0.75 * UV.y;
		COLOR.rgb = mix(COLOR.rgb, tip_col.rgb, 0.55);
	} else if (has_head) {
		vec2 o = UV * vec2(0.45, 1.0) * 4.0;
		float c = cos(lean);
		float s = sin(lean);
		p = top + vec2(c * o.x - s * o.y, s * o.x + c * o.y);
		COLOR = head_col;
	}
	VERTEX = p;
}
