shader_type spatial;
render_mode specular_disabled;
uniform sampler2D atlas : source_color, filter_nearest_mipmap, repeat_disable;
void fragment() {
	vec3 paint = texture(atlas, UV).rgb;
	ALBEDO = paint;
	ROUGHNESS = 1.0;
	ivec2 cell = ivec2(floor(UV * 4.0));
	int tile = cell.y * 4 + cell.x;
	float glass = float(tile == 7 || tile == 13) * step(0.6, paint.r) * step(0.32, paint.g) * (1.0 - step(0.7, paint.b));
	float engine = float(tile == 8) * step(0.45, paint.g) * step(0.45, paint.b);
	EMISSION = paint * (glass * 0.65 + engine * 1.1);
}
void light() {
	float diffuse = max(dot(NORMAL, LIGHT), 0.0);
	float band = diffuse > 0.75 ? 1.0 : (diffuse > 0.35 ? 0.75 : (diffuse > 0.05 ? 0.48 : 0.16));
	DIFFUSE_LIGHT += ALBEDO * LIGHT_COLOR * ATTENUATION * band / 3.14159265;
}
