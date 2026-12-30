shader_type spatial;
uniform int kind = 0;
uniform vec3 a : source_color;
uniform vec3 b : source_color;
varying vec3 w;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = w.xz;
	vec3 c = a;
	if (kind == 0) {          // teak planks, laid along the ship
		float row = floor(p.y * 3.0);
		float off = h(vec2(row, 3.0)) * 3.0;
		float col = floor((p.x + off) / 2.4);
		c = mix(a, b, h(vec2(row, col)));
		float gy = abs(fract(p.y * 3.0) - 0.5) * 2.0;
		float gx = abs(fract((p.x + off) / 2.4) - 0.5) * 2.0;
		c = mix(c, b * 0.62, max(smoothstep(0.9, 0.96, gy), smoothstep(0.985, 0.992, gx)) * 0.55);
	} else if (kind == 1) {   // two-tone tiles
		c = mix(a, b, mod(floor(p.x * 2.0) + floor(p.y * 2.0), 2.0));
	} else if (kind == 2) {   // carpet with a small gold figure
		vec2 q = fract(p) - 0.5;
		c = mix(b, a, smoothstep(0.09, 0.11, abs(q.x) + abs(q.y)));
		c *= 1.0 - 0.16 * smoothstep(0.43, 0.46, abs(q.x) + abs(q.y)) ;
	} else if (kind == 3) {   // sea
		vec2 q = p * 0.55 + 0.6 * sin(p.yx * 0.45 + TIME * 0.4);
		float s = sin(q.x * 1.3 + sin(q.y * 1.1)) * sin(q.y * 1.6 + sin(q.x * 0.8));
		c = mix(a, b, smoothstep(-0.7, 0.8, s));
		vec2 r = vec2(p.x + p.y, (p.y - p.x) * 1.7);          // short crests, level on the screen
		vec2 cell = vec2(floor(r.x / 3.4 + 0.5 * mod(floor(r.y / 1.5), 2.0)), floor(r.y / 1.5));
		vec2 f = vec2(fract(r.x / 3.4 + 0.5 * mod(cell.y, 2.0)) - 0.5, fract(r.y / 1.5) - 0.5);
		float on = step(0.62, h(cell));
		float line = abs(f.y - 0.12 * cos(f.x * 9.0) - 0.1 * sin(TIME + h(cell) * 6.0));
		c = mix(c, vec3(0.32, 0.6, 0.78), on * 0.55 * (1.0 - smoothstep(0.035, 0.06, line)) * (1.0 - smoothstep(0.22, 0.27, abs(f.x))));
	} else if (kind == 4) {   // pool water: a net of light
		vec2 q = p * 2.1 + 0.35 * sin(p.yx * 2.7 + TIME * 1.1);
		float s = abs(sin(q.x + sin(q.y * 0.8))) * abs(sin(q.y + sin(q.x * 1.1)));
		c = mix(b, a, smoothstep(0.0, 0.22, s));
	}
	ALBEDO = c;
	ROUGHNESS = kind >= 3 ? 0.25 : 0.7;
	SPECULAR = kind >= 3 ? 0.35 : 0.15;
}
