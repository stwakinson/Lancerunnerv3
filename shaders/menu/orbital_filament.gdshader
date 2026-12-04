shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;

uniform float elapsed = 0.0;

void fragment() {
	float edge = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 1.5);
	float pulse = 0.8 + 0.2 * sin(UV.y * 24.0 - elapsed * 0.65);
	ALBEDO = vec3(0.82, 0.59, 0.26);
	ALPHA = edge * pulse * 0.14;
}
