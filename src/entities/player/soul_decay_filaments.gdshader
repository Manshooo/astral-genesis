// Волокна тянутся от падающей оболочки к душе. [[Захват тела#Распад оболочки]]
shader_type spatial;
render_mode unshaded, skip_vertex_transform, cull_disabled, depth_draw_never, shadows_disabled, blend_add;

#include "soul_palette.gdshaderinc"

instance uniform vec3 soul_position;
instance uniform float unravel;

varying float intensity;
varying float pulse;

// Изгиб задан в мире. При отрыве выбираем всё более короткий участок той же кривой.
vec3 strand(vec3 root, float u, float phase, float bend) {
	float angle = phase + 4.2 * u - 2.8 * unravel;
	vec3 drift = vec3(cos(angle), 0.8 + 0.45 * sin(angle), sin(angle));
	return mix(root, soul_position, u) + drift * (bend * sin(PI * u) * (1.0 - 0.65 * u));
}

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float span = distance(root, soul_position);
	float phase = float(INSTANCE_ID) * 2.39996;
	float delay = fract(float(INSTANCE_ID) * 0.618034);
	float life = (unravel - 0.39 * delay) / 0.61;
	float head = smoothstep(0.0, 0.44, life);
	float tail = smoothstep(0.49, 1.0, life);
	float u = mix(tail, head, UV.y);
	float bend = min(0.38, span * 0.21) * (0.76 + 0.24 * cos(phase));
	vec3 p = strand(root, u, phase, bend);
	vec3 tangent = strand(root, u + 0.005, phase, bend) - p;
	vec3 view = CAMERA_POSITION_WORLD - p;
	vec3 side = normalize(cross(tangent, view) + vec3(0.0, 1e-7, 0.0));
	pulse = pow(0.5 + 0.5 * cos(9.0 * u - 19.0 * life + phase), 4.0);
	float taper = 0.3 + 0.7 * sin(PI * UV.y);
	float width = (0.020 + 0.009 * pulse) * taper;
	float pixel = 2.0 * length(view) / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	float ribbon = max(width, 1.8 * pixel);
	p += side * (UV.x - 0.5) * ribbon;
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
	intensity = width / ribbon * smoothstep(0.0, 0.18, head - tail)
			* (1.0 - smoothstep(6.0, 10.0, span)) * (1.0 - smoothstep(0.78, 1.0, u));
}

void fragment() {
	float profile = 1.0 - abs(UV.x * 2.0 - 1.0);
	ALBEDO = mix(SOUL_EMBER, SOUL_THREAD, profile * profile) * (0.7 + 1.4 * pulse);
	ALPHA = profile * profile * intensity * 0.62;
}
