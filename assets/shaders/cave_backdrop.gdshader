// Underground back wall of a graph level (src/world/level_backdrop.gd). Drawn
// on one rect covering the whole level in world space; `rooms` is the level's
// module grid (RGBA float: r = depth band, g = room top y, b = room id, a = the
// room's height in modules, 0 outside a room). Pixels in surface rooms (band 0) are transparent, so the sky backdrop
// shows; pixels in underground rooms get a layered cave: a far wall with
// parallax, rock pillars, stalactites hanging from the room top, glowing dots
// (fungi, embers or ice by location) and, in the deep band, Navi cracks.
// Optional `cave_tex` replaces the procedural far wall (seamless art).
// With `tex_fit_room` the painted cave scenes (art drop 057/065/073/081) are
// fitted to the room instead of tiled: x repeats (the art is made seamless in
// x by tools/asset-pipeline/navart/layout.py), y spans the room from its top
// to its floor (at least fit_rows modules; a taller room scales the art up
// evenly, level-review LR-35: no stretched rows, no band edge in a tall hall); the optional `cave_mid_tex` (transparent arches, 058/066/...)
// lies over it at a faster parallax, and the procedural stones, stalactites
// and roots are left out (the art has its own). Target: Compatibility and
// Forward+, two extra texture reads per pixel at most.
shader_type canvas_item;

uniform sampler2D rooms : filter_nearest;
uniform vec2 grid_size = vec2(1.0);
uniform vec2 module_px = vec2(640.0, 360.0);
uniform vec2 cam = vec2(0.0);
uniform vec4 cave_back : source_color = vec4(0.08, 0.1, 0.08, 1.0);
uniform vec4 cave_rock : source_color = vec4(0.15, 0.19, 0.16, 1.0);
uniform vec4 cave_far : source_color = vec4(0.05, 0.07, 0.05, 1.0);
uniform vec4 glow : source_color = vec4(0.56, 0.89, 0.42, 1.0);
uniform float glow_density = 0.1;
uniform vec4 crack : source_color = vec4(0.69, 0.3, 1.0, 1.0);
uniform vec4 roots : source_color = vec4(0.23, 0.2, 0.13, 1.0);
uniform bool use_tex = false;
uniform sampler2D cave_tex : repeat_enable, filter_linear_mipmap;
uniform float tex_scale = 1.0;
group_uniforms painted_cave;
/** Fit the painted far wall to the room height instead of tiling it. */
uniform bool tex_fit_room = false;
/** Transparent mid layer (arches, pillars) over the far wall; alpha blended. */
uniform bool use_mid = false;
// А-5 lite: each x repeat of the fitted cave art is mirrored or not by a
// seeded hash (seamless-in-x art stays seamless under any mirror pattern:
// mirrored edges meet their own twin), so the repeat no longer reads.
uniform bool vary_mirror = false;
uniform float vary_seed = 0.0;
uniform sampler2D cave_mid_tex : repeat_enable, filter_linear_mipmap;
/** Height of the painted layers in module heights (1 = one module tall). */
uniform float fit_rows = 1.0;
group_uniforms;
group_uniforms band_seams;
/** LR-36: px over which a cave fades out toward a neighbouring open-sky room
 * (left, right, above, below), so the surface backdrop and the cave meet in a
 * soft band instead of a hard line at the room edge. 0 = hard edge. */
uniform float edge_feather = 0.0;
/** LR-37: moonlight shaft colour (the location's moon glow) and strength in
 * underground rooms whose top touches an open-sky room; 0 = none. */
uniform vec4 shaft_col : source_color = vec4(0.85, 0.88, 1.0, 1.0);
uniform float shaft_a = 0.0;
/** Shaft width as a share of a module, and its lean (x px per y px). */
uniform float shaft_w = 0.32;
uniform float shaft_lean = 0.22;
group_uniforms;

varying vec2 wpos;

// Room info of module `m` (zero outside the grid).
vec4 room_at(vec2 m) {
	if (m.x < 0.0 || m.y < 0.0 || m.x >= grid_size.x || m.y >= grid_size.y) return vec4(0.0);
	return texture(rooms, (m + 0.5) / grid_size);
}
// 1 when module `m` is an open-sky room (a room of the surface band).
float sky_at(vec2 m) {
	vec4 i = room_at(m);
	return (i.a > 0.5 && i.r < 0.5) ? 1.0 : 0.0;
}

void vertex() {
	wpos = VERTEX;
}

float h1(float n) { return fract(sin(n * 127.1) * 43758.5453); }
float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}
// Repeat coordinate u -> the tile's u with a seeded mirror per whole repeat.
float vary_u(float u, float salt) {
	if (!vary_mirror) return u;
	float ti = floor(u);
	float f = u - ti;
	return h1(ti * 1.37 + vary_seed + salt) < 0.5 ? 1.0 - f : f;
}
float fbm(vec2 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 4; i++) {
		s += a * vnoise(p);
		p = p * 2.03 + vec2(17.0, 9.0);
		a *= 0.5;
	}
	return s;
}


// Painted far wall (+ mid layer) of the room `inf` at this pixel, with the
// room's own depth shading, for tex_fit_room. Used for the pixel's room and,
// near a room edge, for the neighbouring room (RW-01..03 visual-audit
// 2026-12-02: two fitted rooms meet in a soft band instead of a hard seam).
vec3 fit_col(vec4 inf, vec2 qf) {
	float fh = max(module_px.y * fit_rows, module_px.y * inf.a);
	float fy = clamp((wpos.y - inf.g) / fh, 0.0, 1.0);
	vec2 ts = vec2(textureSize(cave_tex, 0));
	float ux = qf.x / (ts.x * (fh / ts.y));
	vec3 c = textureGrad(cave_tex, vec2(vary_u(ux, 0.0), fy), vec2(dFdx(ux), dFdx(fy)), vec2(dFdy(ux), dFdy(fy))).rgb;
	if (use_mid) {
		vec2 ms = vec2(textureSize(cave_mid_tex, 0));
		float mx = (wpos.x - cam.x * 0.4) / (ms.x * (fh / ms.y));
		vec4 mc = textureGrad(cave_mid_tex, vec2(vary_u(mx, 7.3), fy), vec2(dFdx(mx), dFdx(fy)), vec2(dFdy(mx), dFdy(fy)));
		c = mix(c, mc.rgb, mc.a);
	}
	float vy = clamp((wpos.y - inf.g) / (module_px.y * 1.2), 0.0, 1.0);
	return c * mix(0.9, 1.0, smoothstep(0.0, 0.8, vy));
}

// 1 when module `m` shows no cave of its own: an open-sky room, or no room
// at all (the backdrop behind shows there; RW-01 visual-audit 2026-12-02).
float open_at(vec2 m) {
	vec4 i = room_at(m);
	return (i.a < 0.5 || i.r < 0.5) ? 1.0 : 0.0;
}

// 1 when module `m` is an underground room other than room id `rid`.
float other_cave(vec2 m, float rid) {
	vec4 i = room_at(m);
	return (i.a > 0.5 && i.r > 0.5 && abs(i.b - rid) > 0.01) ? 1.0 : 0.0;
}

void fragment() {
	vec2 m = floor(wpos / module_px);
	vec4 info = vec4(0.0);
	if (m.x >= 0.0 && m.y >= 0.0 && m.x < grid_size.x && m.y < grid_size.y) {
		info = texture(rooms, (m + 0.5) / grid_size);
	}
	if (info.a < 0.5 || info.r < 0.5) {
		discard;
	}
	float band = info.r;
	float top_y = info.g;
	float rid = info.b;
	// far wall, parallax 0.35
	vec2 qf = wpos - cam * 0.65;
	vec3 col;
	float fit_h = max(module_px.y * fit_rows, module_px.y * info.a);
	// 0 at the room top, 1 at the room floor
	float fy = clamp((wpos.y - top_y) / fit_h, 0.0, 1.0);
	if (use_tex && tex_fit_room) {
		vec2 ts = vec2(textureSize(cave_tex, 0));
		float wk = fit_h / ts.y;
		float ux = qf.x / (ts.x * wk);
		// textureGrad with the unwrapped derivatives: no mip seam at the mirror lines.
		col = textureGrad(cave_tex, vec2(vary_u(ux, 0.0), fy), vec2(dFdx(ux), dFdx(fy)), vec2(dFdy(ux), dFdy(fy))).rgb;
		if (use_mid) {
			vec2 ms = vec2(textureSize(cave_mid_tex, 0));
			float mk = fit_h / ms.y;
			// mid layer parallax 0.6 (between the far wall and the play plane)
			float mx = (wpos.x - cam.x * 0.4) / (ms.x * mk);
			vec4 mc = textureGrad(cave_mid_tex, vec2(vary_u(mx, 7.3), fy), vec2(dFdx(mx), dFdx(fy)), vec2(dFdy(mx), dFdy(fy)));
			col = mix(col, mc.rgb, mc.a);
		}
	} else if (use_tex) {
		col = texture(cave_tex, qf / (vec2(textureSize(cave_tex, 0)) * tex_scale)).rgb;
	} else {
		float n = fbm(qf * 0.0035);
		float strata = smoothstep(0.42, 0.5, fract(qf.y * 0.006 + n * 1.6)) * 0.25;
		col = mix(cave_far.rgb, cave_back.rgb, n) * (1.0 - strata);
		// far pillars
		float pc = floor(qf.x / 420.0);
		float px = (pc + 0.25 + 0.5 * h1(pc + 3.1)) * 420.0;
		float pw = 40.0 + 60.0 * h1(pc + 7.7);
		float wob = (vnoise(vec2(qf.y * 0.01, pc)) - 0.5) * 30.0;
		if (abs(qf.x - px + wob) < pw && h1(pc + 1.3) < 0.6) {
			col = mix(col, cave_far.rgb * 0.7, 0.8);
		}
	}
	// mid rock texture at parallax 0.7: blocky stones
	vec2 qm = wpos - cam * 0.3;
	// painted caves bring their own rock: the procedural detail fades out
	float proc = (use_tex && tex_fit_room) ? 0.0 : 1.0;
	float rn = fbm(qm * 0.012);
	// soft boulders: smooth noise with a lit upper edge, no hard blocks
	float stone = smoothstep(0.35, 0.75, vnoise(qm / vec2(90.0, 60.0)));
	float lit = clamp(stone - smoothstep(0.35, 0.75, vnoise((qm + vec2(0.0, 8.0)) / vec2(90.0, 60.0))), 0.0, 1.0);
	col += cave_rock.rgb * lit * 0.8 * proc;
	col = mix(col, mix(cave_back.rgb, cave_rock.rgb, stone), 0.5 * smoothstep(0.3, 0.6, rn) * proc);
	// stalactites hanging from the room top (world space)
	float sx = floor(wpos.x / 36.0);
	float sl = (40.0 + 140.0 * h1(sx * 1.7 + rid)) * step(0.45, h1(sx * 3.3 + rid));
	float sd = wpos.y - top_y;
	float sw = 14.0 * (1.0 - clamp(sd / max(sl, 1.0), 0.0, 1.0));
	if (sd > 0.0 && sd < sl && abs(fract(wpos.x / 36.0) - 0.5) * 36.0 < sw) {
		col = mix(col, cave_rock.rgb * 0.8, 0.85 * proc);
	}
	// roots dangling in the roots band
	if (band < 1.5) {
		float rx = floor(wpos.x / 22.0);
		float rl = 60.0 + 260.0 * h1(rx * 5.1 + rid);
		float on = step(0.7, h1(rx * 2.9 + rid));
		float rw = sin(sd * 0.03 + rx) * 4.0;
		if (on > 0.5 && sd > 0.0 && sd < rl && abs(fract(wpos.x / 22.0) * 22.0 - 11.0 + rw) < 1.6) {
			col = mix(col, roots.rgb, 0.9 * proc);
		}
	}
	// glowing dots (fungi / embers / ice), slow pulse
	vec2 gc = floor(qm / 90.0);
	float gh = h2(gc + 11.0);
	if (gh < glow_density) {
		vec2 gp = (gc + 0.2 + 0.6 * vec2(h2(gc + 3.0), h2(gc + 5.0))) * 90.0;
		float d = length(qm - gp);
		float pulse = 0.65 + 0.35 * sin(TIME * (1.0 + gh * 9.0) + gh * 40.0);
		col += glow.rgb * (smoothstep(5.0, 1.5, d) * 0.9 + smoothstep(40.0, 0.0, d) * 0.18) * pulse;
	}
	// Navi cracks in the deep band: thin, in patches, slowly breathing
	if (band > 1.5) {
		float cn = fbm(wpos * 0.003 + 3.0);
		float patch = smoothstep(0.55, 0.7, fbm(wpos * 0.0011 + 40.0));
		float line = smoothstep(0.006, 0.0, abs(cn - 0.5)) * patch;
		float breath = 0.45 + 0.25 * sin(TIME * 1.3 + cn * 20.0);
		col = mix(col, crack.rgb, line * breath);
		col += crack.rgb * smoothstep(0.05, 0.0, abs(cn - 0.5)) * patch * 0.07;
	}
	// depth: darker toward the room's top (vault in shadow), faint bounce light low
	float vy = clamp((wpos.y - top_y) / (module_px.y * 1.2), 0.0, 1.0);
	col *= mix(mix(0.75, 0.9, 1.0 - proc), mix(1.15, 1.0, 1.0 - proc), smoothstep(0.0, 0.8, vy));
	// LR-37: a moonlight shaft from an open-sky room straight above this room's
	// top, leaning, widening and fading as it falls.
	if (shaft_a > 0.0) {
		float top_row = floor(top_y / module_px.y + 0.5);
		float fall = wpos.y - top_y;
		vec2 src = vec2(floor((wpos.x - fall * shaft_lean) / module_px.x), top_row - 1.0);
		if (fall > 0.0 && sky_at(src) > 0.5) {
			float cx = (src.x + 0.5) * module_px.x + fall * shaft_lean;
			float hw = module_px.x * shaft_w * (0.5 + fall / (module_px.y * 3.0));
			float across = 1.0 - smoothstep(hw * 0.35, hw, abs(wpos.x - cx));
			float down = 1.0 - smoothstep(0.0, module_px.y * 1.6, fall);
			float dust = 0.85 + 0.15 * vnoise(vec2(wpos.x * 0.02, wpos.y * 0.01 - TIME * 0.3));
			col += shaft_col.rgb * shaft_a * across * down * dust;
		}
	}
	// RW-01..03: a fitted painted cave blends half-way into a neighbouring
	// underground room's painting over edge_feather px on each side, so the
	// two meet at the same colour (each side mixes 50/50 at the line).
	if (use_tex && tex_fit_room && edge_feather > 0.0) {
		vec2 lo = wpos - m * module_px;
		vec2 hi = module_px - lo;
		vec2 nb[4] = vec2[4](vec2(-1.0, 0.0), vec2(1.0, 0.0), vec2(0.0, -1.0), vec2(0.0, 1.0));
		float dist[4] = float[4](lo.x, hi.x, lo.y, hi.y);
		for (int k = 0; k < 4; k++) {
			if (dist[k] < edge_feather && other_cave(m + nb[k], rid) > 0.5) {
				float t = 0.5 * (1.0 - smoothstep(0.0, edge_feather, dist[k]));
				col = mix(col, fit_col(room_at(m + nb[k]), qf), t);
			}
		}
	}
	// LR-36: fade out toward a neighbouring open-sky room.
	float a = 1.0;
	if (edge_feather > 0.0) {
		vec2 lo = wpos - m * module_px;
		vec2 hi = module_px - lo;
		a = min(a, mix(1.0, smoothstep(0.0, edge_feather, lo.x), open_at(m + vec2(-1.0, 0.0))));
		a = min(a, mix(1.0, smoothstep(0.0, edge_feather, hi.x), open_at(m + vec2(1.0, 0.0))));
		a = min(a, mix(1.0, smoothstep(0.0, edge_feather, lo.y), open_at(m + vec2(0.0, -1.0))));
		a = min(a, mix(1.0, smoothstep(0.0, edge_feather, hi.y), open_at(m + vec2(0.0, 1.0))));
	}
	COLOR = vec4(col, a);
}
