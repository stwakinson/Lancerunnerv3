shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;

uniform float route_length = 1000.0;

uniform float clock = 0.0;

void fragment() {
	float x = UV.x * 2.0 - 1.0;
	float d = UV.y * route_length;
	float t = clock;
	float crossflow = x + 0.045 * sin(d * 0.018 - t * 0.72 + x * 4.0)
		+ 0.023 * sin(d * 0.041 - t * 1.15 - x * 9.0);
	float threads = pow(0.5 + 0.5 * cos(crossflow * 73.0), 9.0);
	float ripple = pow(0.5 + 0.5 * cos(crossflow * 43.0 + d * 0.013 - t * 0.6), 5.0);
	float edge = 1.0 - smoothstep(0.84, 1.0, abs(x));
	float source = exp(-d * 0.07);
	ALBEDO = mix(vec3(0.95, 0.39, 0.08), vec3(1.0, 0.81, 0.4), threads);
	ALPHA = edge * (0.08 + 0.43 * threads + 0.19 * ripple + 0.22 * source);
}
