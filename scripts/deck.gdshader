shader_type spatial;
// Every level surface: planks, tiles, carpet, water. The colour is the instance's, INSTANCE_CUSTOM.x says which.
varying vec3 w;
varying flat float kind;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; kind = INSTANCE_CUSTOM.x; }
void fragment() {
	vec2 p = w.xz;
	vec3 a = COLOR.rgb;
	vec3 c = a;
	if (kind < 0.5) {          // teak planks, laid along the ship
		vec3 b = a * vec3(0.84, 0.76, 0.68);
		float row = floor(p.y * 3.0);
		float off = h(vec2(row, 3.0)) * 3.0;
		float col = floor((p.x + off) / 2.4);
		c = mix(a, b, h(vec2(row, col)));
		float gy = abs(fract(p.y * 3.0) - 0.5) * 2.0;
		float gx = abs(fract((p.x + off) / 2.4) - 0.5) * 2.0;
		c = mix(c, b * 0.62, max(smoothstep(0.88, 0.96, gy), smoothstep(0.985, 0.992, gx)) * 0.5);
	} else if (kind < 1.5) {   // two-tone tiles
		c = mix(a, a * vec3(0.8, 0.82, 0.84), mod(floor(p.x * 2.0) + floor(p.y * 2.0), 2.0));
	} else if (kind < 2.5) {   // carpet with a small gold figure
		vec2 q = fract(p) - 0.5;
		c = mix(vec3(0.85, 0.5, 0.1), a, smoothstep(0.09, 0.11, abs(q.x) + abs(q.y)));
	} else if (kind < 3.5) {   // plain
		c = a;
	} else if (kind > 4.5) {   // pale tiles indoors, a square each
		vec2 q = abs(fract(p) - 0.5) * 2.0;
		c = a * (0.955 + 0.045 * mod(floor(p.x) + floor(p.y), 2.0)) * (1.0 - 0.08 * smoothstep(0.93, 0.98, max(q.x, q.y)));
	} else {   // pool water: a net of light
		vec2 q = p * 2.1 + 0.35 * sin(p.yx * 2.7 + TIME * 1.1);
		float s = abs(sin(q.x + sin(q.y * 0.8))) * abs(sin(q.y + sin(q.x * 1.1)));
		c = mix(vec3(0.38, 0.8, 1.0), a, smoothstep(0.0, 0.22, s));
	}
	ALBEDO = c;
	ROUGHNESS = kind > 3.5 && kind < 4.5 ? 0.25 : 0.7;
	SPECULAR = kind > 3.5 && kind < 4.5 ? 0.35 : 0.15;
}
