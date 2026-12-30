shader_type spatial;
render_mode depth_prepass_alpha;
// A room that is not there yet: itself, washed with mint if it may be built and coral if it may not.
uniform vec3 tint : source_color = vec3(0.4, 0.9, 0.75);
void fragment() {
	ALBEDO = mix(COLOR.rgb, tint, 0.45);
	EMISSION = tint * 0.1;
	ROUGHNESS = 0.8;
	ALPHA = 0.8;
}
