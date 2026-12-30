shader_type spatial;
uniform vec3 a : source_color = vec3(0.05, 0.31, 0.55);
uniform vec3 b : source_color = vec3(0.09, 0.4, 0.62);
uniform float rough = 0.0;      // 0 calm, 1 choppy, 2 a storm
uniform float run = 0.0;        // how far she has sailed: the water slides aft
varying vec3 w;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = w.xz + vec2(run, 0.0);
	vec2 q = p * 0.55 + 0.6 * sin(p.yx * 0.45 + TIME * 0.4);
	float s = sin(q.x * 1.3 + sin(q.y * 1.1)) * sin(q.y * 1.6 + sin(q.x * 0.8));
	vec3 c = mix(a, b, smoothstep(-0.7, 0.8, s));
	vec2 r = vec2(p.x + p.y, (p.y - p.x) * 1.7);          // short crests, level on the screen
	vec2 cell = vec2(floor(r.x / 3.4 + 0.5 * mod(floor(r.y / 1.5), 2.0)), floor(r.y / 1.5));
	vec2 f = vec2(fract(r.x / 3.4 + 0.5 * mod(cell.y, 2.0)) - 0.5, fract(r.y / 1.5) - 0.5);
	float on = step(0.62 - 0.03 * rough, h(cell)) * mix(1.0, 0.35 + 0.65 * smoothstep(-0.2, 0.7, s), min(rough, 1.0));
	float line = abs(f.y - (0.12 + 0.05 * rough) * cos(f.x * 9.0) - 0.1 * sin(TIME * (1.0 + rough * 0.6) + h(cell) * 6.0));
	float fat = 0.035 + 0.045 * rough;
	c = mix(c, mix(vec3(0.32, 0.6, 0.78), vec3(0.85, 0.93, 0.97), rough * 0.5), on * (0.55 + 0.15 * rough) * (1.0 - smoothstep(fat, fat + 0.03, line)) * (1.0 - smoothstep(0.1, 0.16, abs(f.x) - 0.07 - (0.05 + 0.07 * h(cell + 7.0)) * rough)));
	ALBEDO = c;
	ROUGHNESS = 0.3;
	SPECULAR = 0.3;
}
