shader_type spatial;
// Every solid thing: its colour is in its corners. Walkers swing their limbs here, so the game never touches a leg.
uniform float shine = 0.25;
void vertex() {
	if (UV.x != 0.0) {
		float a = sin(INSTANCE_CUSTOM.x) * UV.x * INSTANCE_CUSTOM.y;
		vec2 p = VERTEX.yz - vec2(UV.y, 0.0);
		VERTEX.yz = vec2(p.x * cos(a) - p.y * sin(a), p.x * sin(a) + p.y * cos(a)) + vec2(UV.y, 0.0);
	}
	VERTEX.y += abs(cos(INSTANCE_CUSTOM.x)) * 0.035 * INSTANCE_CUSTOM.y;
}
void fragment() {
	ALBEDO = COLOR.rgb;      // Compatibility has already made corner colours linear
	ROUGHNESS = 0.6;
	SPECULAR = shine;
	RIM = 0.12;
}
