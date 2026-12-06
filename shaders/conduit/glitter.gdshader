shader_type spatial;
render_mode unshaded, blend_add, skip_vertex_transform, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://shaders/conduit/conduit_common.gdshaderinc"
uniform bool local_field = false;
uniform float field_length = 620.0;
varying float sparkle;
varying float visibility;
varying vec3 gold_colour;

void vertex() {
	float seed = INSTANCE_CUSTOM.x;
	float chunk_start = INSTANCE_CUSTOM.y;
	float chunk_span = max(INSTANCE_CUSTOM.z, 0.001);
	float variety = INSTANCE_CUSTOM.w;
	float visible_span = local_field ? min(field_length, chunk_span) : chunk_span;
	float center_along = camera_valid ? camera_position.y : span * 0.5;
	float field_start = local_field ? clamp(center_along - visible_span * 0.5, 0.0, max(0.0, span - visible_span)) : chunk_start;
	float speed = 78.0 + variety * 37.0;
	// Subtract the moving window origin: world-space flow must not inherit
	// camera velocity when the fixed spark population is recentered.
	float phase_anchor = local_field ? field_start : 0.0;
	float local_along = mod(seed * visible_span + clock * speed * flow_sign - phase_anchor, visible_span);
	float along = field_start + local_along;
	float angle = seed * 71.2 + along * 0.023 + clock * 0.18;
	float cluster = 0.75 + 0.25 * sin(along * 0.031 - clock * 0.6 + seed * 13.0);
	float radius = (0.6 + variety * 9.0) * cluster * width_scale;
	vec3 center = conduit_center(along) + vec3(cos(angle) * radius, 0.0, sin(angle) * radius);
	float size = (0.18 + variety * variety * variety * 0.95) * width_scale;
	vec2 direction = (MODELVIEW_MATRIX * vec4(0.0, flow_sign, 0.0, 0.0)).xy;
	if (length(direction) < 0.001) { direction = vec2(0.0, 1.0); }
	direction = normalize(direction);
	vec2 sideways = vec2(-direction.y, direction.x);
	float vertex_along = local_field ? along : local_along;
	vec3 p = (MODELVIEW_MATRIX * vec4(center.x, vertex_along, center.z, 1.0)).xyz;
	p.xy += sideways * VERTEX.x * size + direction * VERTEX.y * size * (1.4 + variety * 2.2);
	VERTEX = p;
	float boundary = smoothstep(0.0, 7.0, local_along) * smoothstep(0.0, 7.0, visible_span - local_along);
	visibility = boundary * conduit_visibility(center);
	float pulse = pow(0.5 + 0.5 * sin(clock * (3.0 + variety * 4.0) + seed * 98.0), 5.0);
	sparkle = 0.42 + 0.58 * pulse;
	gold_colour = mix(vec3(1.0, 0.60, 0.12), vec3(1.0, 0.98, 0.82), variety);
}

void fragment() {
	vec2 p = abs(UV * 2.0 - 1.0);
	float body = max(0.0, 1.0 - p.x) * pow(max(0.0, 1.0 - p.y), 1.3);
	float cross_glint = pow(max(0.0, 1.0 - p.x), 5.0) + pow(max(0.0, 1.0 - p.y), 12.0) * 0.35;
	float grain = 1.0 - smoothstep(0.08, 0.23, max(p.x, p.y));
	ALBEDO = gold_colour;
	EMISSION = gold_colour * (1.0 + grain * 1.2);
	ALPHA = min(1.0, grain + body * 0.8 + cross_glint * 0.30) * visibility * sparkle * (0.75 + style_weights.z * 0.18) * intensity;
}
