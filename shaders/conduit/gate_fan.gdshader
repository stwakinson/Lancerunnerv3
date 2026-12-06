shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://shaders/conduit/conduit_common.gdshaderinc"
varying vec3 route_position;
varying float fan_phase;

void vertex() {
	fan_phase = COLOR.r * 6.28318530718;
	VERTEX.xz += conduit_center(UV.y).xz;
	route_position = vec3(VERTEX.x, UV.y, VERTEX.z);
}

void fragment() {
	float across = max(0.0, 1.0 - abs(UV.x * 2.0 - 1.0));
	float taper = pow(max(0.0, sin(clamp(UV2.x, 0.0, 1.0) * 3.14159265359)), 0.65);
	float flutes = pow(0.5 + 0.5 * sin(UV.x * 29.0 + fan_phase), 3.0);
	float pulse = 0.7 + 0.3 * sin((UV.y - clock * 75.0 * flow_sign) * 0.14 + fan_phase);
	vec3 colour = mix(vec3(1.0, 0.48, 0.06), vec3(1.0, 0.91, 0.61), across);
	ALBEDO = colour;
	EMISSION = colour * 1.15;
	ALPHA = across * taper * (0.38 + flutes * 0.62) * pulse * conduit_visibility(route_position) * (0.12 + style_weights.z * 0.30) * intensity;
}
