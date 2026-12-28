// Электроды и ткань используют один атлас. Меняем тон только у образца.
shader_type spatial;

uniform sampler2D albedo_map : source_color, filter_linear_mipmap;
uniform sampler2D orm_map : filter_linear_mipmap;
uniform vec3 tissue : source_color = vec3(0.81, 0.735, 0.7);

void fragment() {
	vec3 pigment = texture(albedo_map, UV).rgb;
	vec3 orm = texture(orm_map, UV).rgb;
	float tone = dot(pigment, vec3(0.3, 0.59, 0.11));
	ALBEDO = mix(tissue * (0.43 + 1.08 * tone), pigment, 0.12);
	AO = orm.r;
	ROUGHNESS = mix(0.56, orm.g, 0.38);
	SPECULAR = 0.32;
}
