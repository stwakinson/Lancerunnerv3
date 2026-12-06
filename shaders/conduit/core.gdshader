shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
#include "res://shaders/conduit/conduit_common.gdshaderinc"
varying vec3 route_position;
varying float strand_phase;

void vertex() {
	float d = UV.y;
	strand_phase = COLOR.r * 6.28318530718;
	VERTEX.xz = conduit_rotation(strand_phase + sin(d * 0.021 - clock * 0.4) * 0.12) * VERTEX.xz;
	VERTEX.xz += conduit_center(d).xz;
	route_position = vec3(VERTEX.x, d, VERTEX.z);
}

void fragment() {
	float cross_section = abs(UV.x * 2.0 - 1.0);
	float glint = pow(0.5 + 0.5 * sin((UV.y - clock * 105.0 * flow_sign) * 0.19 + strand_phase), 16.0);
	float edge = 0.65 + 0.22 * sin(UV.y * 0.11 + strand_phase);
	if (intensity < 0.001 || cross_section > edge || conduit_visibility(route_position) < 0.38) { discard; }
	vec3 champagne = mix(vec3(0.79, 0.47, 0.15), vec3(1.0, 0.91, 0.63), 1.0 - cross_section * 0.55);
	ALBEDO = champagne * min(intensity, 1.0);
	EMISSION = champagne * (0.45 + glint * 1.35) * style_weights.x * intensity;
}
