shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 end_delta = vec3(0.0, 0.0, -48.0);
uniform vec3 camera_local = vec3(0.0, 20.0, 40.0);
uniform float clock = 0.0;
uniform float strength = 1.0;
uniform float width_scale = 1.0;
varying float fork;
varying float thread;

void vertex() {
	float id = floor(COLOR.r * 4.0 + 0.5);
	float t = UV.x;
	vec3 axis = normalize(end_delta);
	vec3 helper = abs(axis.y) > 0.96 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0);
	vec3 right = normalize(cross(axis, helper));
	vec3 up = normalize(cross(right, axis));
	fork = step(2.5, id);
	float branch_start = id < 3.5 ? 0.31 : 0.59;
	float along = mix(t, branch_start + t * 0.22, fork);
	float envelope = sin(along * PI);
	vec3 centre = end_delta * along;
	centre += up * sin(along * 8.0 - clock * 4.0) * envelope * 1.2 * width_scale;
	centre += right * sin(along * 12.0 - clock * 6.0) * envelope * 0.8 * width_scale;
	float phase = id * 2.094395;
	float radius = envelope * (0.4 + id * 0.32) * width_scale;
	centre += right * cos(along * 10.0 + phase + clock * 1.6) * radius * (1.0 - fork);
	centre += up * sin(along * 9.0 + phase - clock) * radius * (1.0 - fork);
	centre += (right * (id < 3.5 ? -1.0 : 1.0) * 4.5 + up * 2.8) * t * fork * width_scale;
	vec3 to_eye = camera_local - centre;
	vec3 eye = length(to_eye) > 0.001 ? normalize(to_eye) : up;
	vec3 side = cross(axis, eye);
	if (length(side) < 0.01) { side = right; }
	side = normalize(side);
	float width = (id < 0.5 ? 0.65 : 0.4) * width_scale;
	width *= mix(1.0, 0.5, fork) * (0.35 + 0.65 * sin(t * PI));
	VERTEX = centre + side * VERTEX.x * width;
	thread = id;
}

void fragment() {
	float side = abs(UV.y * 2.0 - 1.0);
	float halo = pow(max(0.0, 1.0 - side), 1.8);
	float core = 1.0 - smoothstep(0.05, 0.27, side);
	float glints = pow(0.5 + 0.5 * sin(UV.x * 130.0 - clock * 24.0 + thread * 3.1), 22.0);
	float tips = smoothstep(0.0, 0.025, UV.x) * (1.0 - smoothstep(0.83, 1.0, UV.x) * fork);
	vec3 gold = mix(vec3(1.0, 0.48, 0.08), vec3(1.0, 0.94, 0.70), core);
	ALBEDO = gold * (1.0 + glints * 0.7);
	EMISSION = gold * (0.5 + core * 1.6 + glints);
	ALPHA = (halo * 0.25 + core * 0.65 + glints * halo * 0.5) * tips * strength;
}
