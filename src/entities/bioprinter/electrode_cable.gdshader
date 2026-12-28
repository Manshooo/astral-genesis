// Локальный ноль меша — Feed. Высота до Tip отрицательна для верхних проводов.
shader_type spatial;

uniform sampler2D albedo_map : source_color, filter_linear_mipmap;
uniform sampler2D orm_map : filter_linear_mipmap;

instance uniform float rest_height = 1.0;
instance uniform vec3 tip_offset = vec3(0.0);
instance uniform vec3 bend = vec3(0.0);

void vertex() {
	float t = clamp(VERTEX.y / rest_height, 0.0, 1.0);
	float arc = 4.0 * t * (1.0 - t);
	// На обоих концах производная равна нулю, поэтому гильзы не изламываются.
	VERTEX += smoothstep(0.0, 1.0, t) * tip_offset + arc * arc * bend;
	vec3 slope = (1.5 * arc * tip_offset + 8.0 * arc * (1.0 - 2.0 * t) * bend) / rest_height;
	NORMAL.y -= dot(NORMAL, slope) / (1.0 + slope.y);
	NORMAL = normalize(NORMAL);
}

void fragment() {
	ALBEDO = texture(albedo_map, UV).rgb;
	vec3 orm = texture(orm_map, UV).rgb;
	AO = orm.r;
	ROUGHNESS = orm.g;
	METALLIC = orm.b;
}
