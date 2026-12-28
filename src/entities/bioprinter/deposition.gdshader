// Высота фронта задана в метрах от начала координат тела в позе печати.
shader_type spatial;
render_mode cull_disabled;

uniform sampler2D albedo_map : source_color, filter_linear_mipmap;
uniform sampler2D orm_map : filter_linear_mipmap;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap;
instance uniform float front = -1.0;
varying vec3 point;

void vertex() {
	point = VERTEX;
}

void fragment() {
	float veins = sin(57.0 * point.x + 4.0 * sin(point.y * 80.0)) * cos(68.0 * point.z + point.x * 89.0);
	float depth = front - point.y + 0.005 * veins;
	if (depth < 0.0) {
		discard;
	}
	float soft = 1.0 - smoothstep(0.035, 0.25, depth + veins * 0.019);
	float hot = 1.0 - smoothstep(0.0, 0.042, depth);
	float lines = 0.5 + 0.5 * sin(point.y * 530.0 + veins * 0.65);
	vec3 gel = mix(vec3(0.12,0.022,0.026), vec3(0.64,0.19,0.11), lines * 0.43 + veins * 0.2 + 0.27);
	vec3 orm = texture(orm_map, UV).rgb;
	ALBEDO = mix(texture(albedo_map, UV).rgb, gel, soft);
	ROUGHNESS = mix(orm.g, 0.19, soft);
	METALLIC = orm.b * (1.0 - soft);
	AO = orm.r;
	NORMAL_MAP = texture(normal_map, UV).rgb;
	NORMAL_MAP_DEPTH = 1.0 - soft;
	EMISSION = vec3(1.0,0.28,0.09) * (hot * 2.6 + (0.09 + lines * 0.15) * soft);
	if (!FRONT_FACING) {
		// На внутренней стороне восстанавливаем точку среза вдоль луча камеры.
		// Рисунок геля остаётся на высоте печати при смене ракурса.
		mat3 local_to_view = mat3(VIEW_MATRIX * MODEL_MATRIX);
		vec3 ray = transpose(local_to_view) * VIEW;
		vec2 cap = point.xz + ray.xz * max(front - point.y, 0.0) / max(ray.y, 0.02);
		float swirl = sin(cap.x * 59.0 + 2.5 * sin(cap.y * 43.0) + front * 7.0);
		float grain = sin(192.0 * cap.y + 1.4 * swirl + sin(cap.x * 113.0));
		float fiber = sin(376.0 * cap.x + grain + 3.0 * swirl);
		float cells = clamp(0.58 + 0.2 * swirl + 0.15 * grain + 0.11 * fiber, 0., 1.);
		ALBEDO = mix(vec3(0.32,0.042,0.022), vec3(0.97,0.38,0.15), cells);
		EMISSION = ALBEDO * 0.88;
		ROUGHNESS = 0.22;
		METALLIC = 0.0;
		AO = 1.0;
		NORMAL_MAP_DEPTH = 0.0;
		NORMAL = normalize(local_to_view * vec3(0.045 * grain, 1.0, 0.045 * fiber));
	}
}
