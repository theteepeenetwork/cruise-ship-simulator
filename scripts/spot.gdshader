shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never;
// Things lying on the deck that you can see through: grime, the jam map, lamplight, the ring that says what mood somebody is in.
// INSTANCE_CUSTOM.x: 0 a square, 1 a blot, 2 a soft glow, 3 a ring.
varying flat float kind;
void vertex() { kind = INSTANCE_CUSTOM.x; }
void fragment() {
	float d = length(UV - 0.5) * 2.0;
	float k = 1.0;
	if (kind > 2.5) { k = smoothstep(1.0, 0.93, d) * smoothstep(0.62, 0.7, d); }
	else if (kind > 1.5) { k = pow(max(0.0, 1.0 - d), 1.4); }
	else if (kind > 0.5) { k = smoothstep(1.0, 0.85, d); }
	ALBEDO = COLOR.rgb;
	ALPHA = COLOR.a * k;
}
