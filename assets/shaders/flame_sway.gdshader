// Living flame for a painted fire layer (CampFire, owner 2026-12-01): the
// flame texture sways and licks upward, more at the tips than at the base,
// and flickers in brightness. sway = px-free UV amount; the texture is padded
// so the sway never clips.
shader_type canvas_item;

uniform float sway = 0.035;
uniform float lick = 0.03;
uniform float speed = 1.0;
uniform float seed = 0.0;

void fragment() {
	float t = TIME * speed + seed;
	float k = clamp(1.0 - UV.y * 1.15, 0.0, 1.0);  // 0 at the logs, 1 at the tips
	k = k * k;
	vec2 uv = UV;
	uv.x += (sin(UV.y * 13.0 - t * 6.5) * sway + sin(UV.y * 29.0 - t * 10.3) * sway * 0.35) * k;
	uv.y += (sin(UV.x * 11.0 + t * 4.1) * lick + sin(t * 8.7 + UV.x * 3.0) * lick * 0.5) * k;
	vec4 c = texture(TEXTURE, uv);
	float fl = 0.88 + 0.08 * sin(t * 13.0 + UV.y * 5.0) + 0.06 * sin(t * 21.0);
	COLOR = vec4(c.rgb * fl, c.a) * COLOR;
}
