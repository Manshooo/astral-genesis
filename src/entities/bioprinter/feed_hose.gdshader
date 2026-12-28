// Подающий шланг втягивается в потолочную муфту. Координаты относительно выхода.
shader_type spatial;
uniform sampler2D albedo_map : source_color, filter_linear_mipmap;
uniform sampler2D orm_map : filter_linear_mipmap;
instance uniform float drop = 1.601;
instance uniform float sway = 0.0;

void vertex() {
	float t = clamp(-VERTEX.y / 1.601, 0.0, 1.0);
	float arc = 4.0 * t * (1.0 - t);
	VERTEX.y += (1.601 - drop) * t;
	VERTEX.z += arc * (sway - 0.06 * (1.0 - drop / 1.601));
	NORMAL.y *= 1.601 / drop;
	NORMAL = normalize(NORMAL);
}

void fragment() {
	vec3 orm = texture(orm_map, UV).rgb;
	ALBEDO = texture(albedo_map, UV).rgb;
	AO = orm.r;
	ROUGHNESS = orm.g;
	METALLIC = orm.b;
}
