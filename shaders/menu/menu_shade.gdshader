shader_type canvas_item;
void fragment() {
	float left_shade = 0.82 * (1.0 - smoothstep(0.0, 0.48, UV.x));
	float edge = smoothstep(0.36, 0.76, abs(UV.y - 0.5)) * 0.42;
	COLOR = vec4(0.018, 0.032, 0.055, max(left_shade, edge));
}
