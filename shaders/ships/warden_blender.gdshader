shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// The atlas alpha channel stores light, not transparency. The hull stays opaque.
uniform sampler2D atlas : source_color, filter_nearest, repeat_disable;
uniform float glow_strength : hint_range(0.0, 4.0) = 1.0;

void fragment() {
	vec4 texel = texture(atlas, UV);
	ALBEDO = texel.rgb * COLOR.rgb;
	ROUGHNESS = 0.88;
	METALLIC = 0.12;
	SPECULAR = 0.22;
	EMISSION = texel.rgb * texel.a * glow_strength;
}
