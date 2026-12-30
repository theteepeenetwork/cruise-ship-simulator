shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;
// The dark outline: the same shape again, a little fatter and inside out.
uniform float wide = 0.02;
uniform vec3 ink : source_color = vec3(0.13, 0.11, 0.2);
void vertex() {
	if (UV.x != 0.0) {
		float a = sin(INSTANCE_CUSTOM.x) * UV.x * INSTANCE_CUSTOM.y;
		vec2 p = VERTEX.yz - vec2(UV.y, 0.0);
		VERTEX.yz = vec2(p.x * cos(a) - p.y * sin(a), p.x * sin(a) + p.y * cos(a)) + vec2(UV.y, 0.0);
	}
	VERTEX.y += abs(cos(INSTANCE_CUSTOM.x)) * 0.035 * INSTANCE_CUSTOM.y;
	VERTEX += normalize(NORMAL) * wide;
}
void fragment() { ALBEDO = ink; }
