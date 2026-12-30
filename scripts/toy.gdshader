shader_type spatial;
// Every solid thing: its colour is in its corners. Walkers swing their limbs here, so the game never touches a leg.
// INSTANCE_CUSTOM: how far through a step, how hard they are walking, mood (0 to 1, or below 0 for the crew), and how they feel (1 the lurgy, 2 tired, 3 tipsy).
uniform float shine = 0.25;
varying vec4 how;
void vertex() {
	if (UV.x != 0.0) {
		float a = sin(INSTANCE_CUSTOM.x) * UV.x * INSTANCE_CUSTOM.y;
		vec2 p = VERTEX.yz - vec2(UV.y, 0.0);
		VERTEX.yz = vec2(p.x * cos(a) - p.y * sin(a), p.x * sin(a) + p.y * cos(a)) + vec2(UV.y, 0.0);
	}
	VERTEX.y += abs(cos(INSTANCE_CUSTOM.x)) * 0.035 * INSTANCE_CUSTOM.y;
	how = INSTANCE_CUSTOM;
}
void fragment() {
	vec3 c = COLOR.rgb;      // Compatibility has already made corner colours linear
	if (COLOR.a < 0.75) {      // skin: it reddens as the mood goes
		c = mix(c, vec3(0.85, 0.07, 0.04), how.z < 0.0 ? 0.0 : 0.62 * smoothstep(0.42, 0.12, how.z));
		c = how.w > 2.5 ? mix(c, vec3(0.9, 0.12, 0.15), 0.4) : c;
		c = how.w > 0.5 && how.w < 1.5 ? vec3(0.45, 0.72, 0.13) : c;
	}
	if (how.w > 0.5 && how.w < 1.5) { c = mix(c, vec3(0.2, 0.4, 0.05), 0.35); }
	if (how.w > 1.5 && how.w < 2.5) { c *= 0.6; }
	ALBEDO = c;
	ROUGHNESS = 0.6;
	SPECULAR = shine;
	RIM = 0.12;
}
