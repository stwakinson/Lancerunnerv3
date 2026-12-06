shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform float clock = 0.0;
uniform float capture_pulse = 0.0;
uniform vec3 observer_local = vec3(0.0, -4.0, 0.0);
uniform bool observer_valid = false;
varying vec3 lens_position;

float cell_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	vec2 p = UV * 2.0 - 1.0;
	float radial = length(p);
	float anchored = max(0.0, 1.0 - radial * radial);
	// The authored shallow bowl gives the threshold a real silhouette at an angle.
	// Only a tiny displacement is needed for the glass-like breathing motion.
	VERTEX.y += sin(radial * 19.0 - clock * 1.5 + p.x * 2.5) * anchored * 0.006;
	VERTEX.y -= capture_pulse * anchored * 0.012;
	lens_position = VERTEX;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float radial = length(p);
	if (radial > 1.0) { discard; }
	float angle = atan(p.y, p.x);
	float edge_mask = 1.0 - smoothstep(0.985, 1.0, radial);
	float fresnel = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 2.0);
	float rim = exp(-pow((radial - 0.945) * 24.0, 2.0));
	float curved_phase = radial * 38.0 - clock * 2.8 + sin(angle * 3.0 + clock * 0.19) * 1.1;
	float arcs = pow(0.5 + 0.5 * sin(curved_phase), 14.0);
	float broken = 0.18 + 0.82 * pow(0.5 + 0.5 * sin(angle * 2.0 - clock * 0.28 + radial * 2.0), 3.0);
	float fine = pow(0.5 + 0.5 * sin(angle * 15.0 + radial * 7.0 - clock * 0.43), 24.0);
	vec2 grid = p * 44.0;
	vec2 cell = floor(grid);
	float seed = cell_hash(cell);
	vec2 point = abs(fract(grid) - 0.5);
	float sparkle = step(0.976, seed) * exp(-dot(point, point) * 100.0);
	sparkle *= pow(0.5 + 0.5 * sin(clock * (2.0 + seed * 5.0) + seed * 74.0), 6.0);
	float pulse_wave = pow(max(0.0, 1.0 - abs(radial - (1.0 - capture_pulse)) * 9.0), 2.0) * capture_pulse;
	float body = 0.035 + fresnel * 0.20;
	float light = rim * 0.28 + arcs * broken * (0.11 + radial * 0.10) + fine * rim * 0.11 + sparkle * 0.55;
	light += pulse_wave * 0.16;
	float clarity = 1.0;
	if (observer_valid) {
		clarity = smoothstep(0.025, 0.15, distance(lens_position, observer_local));
	}
	vec3 amber = vec3(1.0, 0.53, 0.12);
	vec3 champagne = vec3(1.0, 0.94, 0.72);
	vec3 colour = mix(amber, champagne, clamp(arcs * broken * 0.65 + sparkle + fresnel * 0.35, 0.0, 1.0));
	ALBEDO = colour;
	EMISSION = colour * (0.65 + arcs * broken * 1.3 + sparkle * 2.0 + capture_pulse * 0.35);
	ALPHA = min(0.65, body + light) * edge_mask * clarity;
}
