shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;

uniform float elapsed = 0.0;
uniform vec3 stream_color : source_color = vec3(0.82, 0.59, 0.26);
uniform float direction = 1.0;

void fragment() {
	float edge = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 1.5);
	float pulse = 0.65 + 0.35 * pow(0.5 + 0.5 * sin(UV.y * 70.0 + elapsed * 6.0 * direction), 3.0);
	ALBEDO = stream_color;
	ALPHA = edge * pulse * 0.2;
}
