shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D diffuse_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D mask_texture : filter_linear_mipmap, repeat_enable;
uniform vec4 shirt_tint : source_color = vec4(1.0);
uniform vec4 pants_tint : source_color = vec4(1.0);
uniform vec4 hair_tint : source_color = vec4(1.0);
uniform float surface_roughness : hint_range(0.0, 1.0) = 0.82;

void fragment() {
	vec4 diffuse = texture(diffuse_texture, UV);
	vec3 mask = texture(mask_texture, UV).rgb;
	vec3 tint = mix(vec3(1.0), shirt_tint.rgb, clamp(mask.r, 0.0, 1.0));
	tint = mix(tint, pants_tint.rgb, clamp(mask.g, 0.0, 1.0));
	tint = mix(tint, hair_tint.rgb, clamp(mask.b, 0.0, 1.0));
	ALBEDO = diffuse.rgb * tint;
	ALPHA = diffuse.a;
	ROUGHNESS = surface_roughness;
}
