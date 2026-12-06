shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://shaders/conduit/conduit_common.gdshaderinc"
uniform float veil = 0.0;
varying vec3 route_position;
varying float strand_phase;

void vertex() {
	float d = UV.y;
	strand_phase = COLOR.r * 6.28318530718;
	float advected = d - clock * 68.0 * flow_sign;
	float angle = advected * 0.047 + strand_phase;
	float envelope = sin(3.14159265359 * clamp(d / max(span, 0.001), 0.0, 1.0));
	float radius = mix(6.4, 8.5, veil) * width_scale * (0.25 + envelope * 0.75);
	radius *= 0.8 + 0.2 * sin(d * 0.027 + strand_phase + clock * 0.22);
	vec2 center = vec2(cos(angle), sin(angle)) * radius + conduit_center(d).xz;
	vec2 across = conduit_rotation(angle + 0.4) * vec2(1.0, 0.0);
	if (camera_valid) {
		vec2 to_eye = camera_position.xz - center;
		if (length(to_eye) > 0.01) {
			vec2 facing = normalize(vec2(-to_eye.y, to_eye.x));
			across = normalize(mix(across, facing, mix(0.18, 0.92, veil)));
		}
	}
	float billow = 0.76 + 0.24 * sin(advected * 0.034 + strand_phase + UV.x * 0.2);
	VERTEX.xz = across * VERTEX.x * billow + center;
	route_position = vec3(VERTEX.x, d, VERTEX.z);
}

void fragment() {
	float edge = pow(max(0.0, 1.0 - abs(UV.x * 2.0 - 1.0)), mix(0.70, 1.25, veil));
	float advected = UV.y - clock * 92.0 * flow_sign;
	float torn = sin(advected * 0.046 + strand_phase * 1.7) + sin(advected * 0.119 + UV.x * 5.0 + strand_phase) * 0.4;
	float broken = 0.14 + 0.86 * smoothstep(-0.9, 0.38, torn);
	float striae = pow(0.5 + 0.5 * sin(UV.x * 48.0 + sin(UV.y * 0.025 + strand_phase) * 2.0), 8.0);
	float bright = pow(0.5 + 0.5 * sin(advected * 0.19 + strand_phase), 12.0);
	vec3 honey = mix(vec3(1.0, 0.42, 0.035), vec3(1.0, 0.78, 0.24), edge * 0.65 + bright * 0.35);
	vec3 colour = mix(honey, vec3(1.0, 0.94, 0.70), bright * 0.65 + striae * 0.12);
	ALBEDO = colour * min(intensity, 1.0);
	EMISSION = colour * (0.7 + bright * 1.2 + striae * 0.35) * intensity;
	float body = mix(0.58 * style_weights.y, 0.30 * style_weights.z, veil);
	ALPHA = edge * broken * (0.68 + striae * 0.32) * conduit_visibility(route_position) * body * intensity;
}
