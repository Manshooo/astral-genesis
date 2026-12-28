// Камера, силовой блок и дверца. Износ и грязь остаются в исходных картах.
shader_type spatial;

uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_map : filter_linear_mipmap_anisotropic;
uniform vec3 enamel : source_color = vec3(0.74, 0.78, 0.72);

void fragment() {
	vec3 base = texture(albedo_map, UV).rgb;
	vec3 orm = texture(orm_map, UV).rgb;
	float value = dot(base, vec3(0.3, 0.59, 0.11));
	// Не тонируем охру переключателей, содержимое кассет и резиновые швы.
	float chroma = (max(base.r, max(base.g, base.b)) - min(base.r, min(base.g, base.b))) / max(value, 0.01);
	float paint = (1.0 - smoothstep(0.29, 0.72, chroma)) * smoothstep(0.012, 0.057, value);
	vec3 finish = enamel * (value * 2.1 + 0.036);
	ALBEDO = mix(base, finish, paint * 0.76);
	METALLIC = orm.b * (1.0 - 0.24 * paint);
	ROUGHNESS = mix(orm.g, max(orm.g, 0.51), paint);
	AO = orm.r;
}
