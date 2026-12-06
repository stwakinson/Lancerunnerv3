uniform float clock = 0.0;
uniform float flow_sign = 1.0;
uniform float span = 650.0;
uniform float width_scale = 1.0;
uniform float intensity = 1.0;
uniform bool weave = true;
uniform vec3 style_weights = vec3(1.0, 0.85, 0.65);
uniform vec3 ship_position = vec3(0.0);
uniform vec3 camera_position = vec3(0.0);
uniform bool ship_valid = false;
uniform bool camera_valid = false;

vec3 conduit_center(float along) {
	float d = clamp(along, 0.0, span);
	float envelope = sin(3.14159265359 * d / max(span, 0.001));
	vec2 offset = vec2(0.0);
	if (weave) {
		offset.x = (sin(d * 0.025 + clock * 0.65) * 3.0 + sin(d * 0.061 - clock * 0.8) * 1.1) * envelope;
		offset.y = cos(d * 0.019 - clock * 0.5) * 2.3 * envelope;
	}
	return vec3(offset.x, d, offset.y);
}

mat2 conduit_rotation(float angle) {
	return mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle)));
}

float conduit_visibility(vec3 p) {
	float result = 1.0;
	if (ship_valid) {
		result *= smoothstep(5.0 * width_scale, 24.0 * width_scale, distance(p, ship_position));
	}
	if (camera_valid) {
		result *= smoothstep(2.0 * width_scale, 13.0 * width_scale, distance(p, camera_position));
	}
	return result;
}
