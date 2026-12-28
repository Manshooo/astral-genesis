// Свободные нити души вьются вокруг ядра, тянутся по следу и изгибаются к существам.
// [[Захват тела#Облик души вне тела]]
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;

#include "res://src/entities/player/soul_path.gdshaderinc"

const int THREAD_COUNT = 12;
uniform vec4 attraction[THREAD_COUNT];

group_uniforms shape;
// Радиус у ядра и вылет кончика в покое, м.
uniform float core_radius : hint_range(0.0, 0.3, 0.005) = 0.03;
uniform float reach : hint_range(0.1, 1.5, 0.01) = 0.55;
// Сколько радиан волокно навивает от корня до кончика и как быстро кружит.
uniform float winding : hint_range(0.0, 8.0, 0.1) = 2.8;
uniform float spin : hint_range(0.0, 2.0, 0.01) = 0.45;
uniform float surface_root_radius : hint_range(0.0, 0.5, 0.01) = 0.0;
uniform float root_angle = 0.0;
// Блуждание кончика в стороны, м.
uniform float wander : hint_range(0.0, 0.6, 0.01) = 0.16;
// На ходу кончик отстаёт на эту долю следа, а пучок сужается к хвосту.
uniform float drag : hint_range(0.0, 1.0, 0.01) = 0.9;
uniform float flow_narrow : hint_range(0.0, 1.0, 0.01) = 0.45;
uniform float width : hint_range(0.002, 0.1, 0.001) = 0.045;
// Тоньше стольких пикселей лента не рисуется — вместо этого бледнеет: иначе вдали рябит.
uniform float min_pixels : hint_range(0.5, 4.0, 0.1) = 1.6;

group_uniforms look;
#include "soul_palette.gdshaderinc"

uniform vec3 color_root : source_color = SOUL_THREAD;
uniform vec3 color_tip : source_color = SOUL_EMBER;
uniform float energy : hint_range(0.0, 8.0, 0.05) = 3.0;
uniform float pulse_speed : hint_range(0.0, 10.0, 0.1) = 4.0;
uniform float pulse_amount : hint_range(0.0, 1.0, 0.01) = 0.5;
uniform float root_fade : hint_range(0.0, 0.8, 0.01) = 0.0;

group_uniforms decay_look;
// На исходе запаса: доля погасших волокон, провисание кончиков (м) и общее побледнение.
uniform float decay_cull : hint_range(0.0, 1.0, 0.01) = 0.75;
uniform float decay_droop : hint_range(0.0, 1.5, 0.01) = 0.45;
uniform float decay_fade : hint_range(0.0, 1.0, 0.01) = 0.45;

group_uniforms;
instance uniform float decay = 0.0;
instance uniform float visual_scale = 1.0;

varying float v_along;
varying float v_id;
varying float v_thin;
varying flat float v_presence;
varying flat float v_pull;


float hash(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}


vec3 thread_point(float id, float s, float t, vec4 pull, float presence) {
	float h = hash(id + 1.3);
	float g = hash(id + 5.9);
	// У каждого волокна своя плоскость витка — пучок объёмный, а не диск.
	vec3 axis = normalize(vec3(hash(id + 9.0), hash(id + 26.3), hash(id + 50.7)) * 2.0 - 1.0);
	vec3 u = normalize(cross(axis, abs(axis.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
	vec3 v = cross(axis, u);
	float dir = h > 0.5 ? 1.0 : -1.0;
	// На ходу витки распускаются: волокно тянется вдоль следа, а не кружит.
	float ang = id * 2.399 + dir * (s * winding * mix(1.0, 0.35, flow) * (0.5 + 0.9 * h) + t * spin * (0.6 + 0.8 * g));
	float rad = (core_radius + reach * s * mix(0.45, 1.0, presence)) * (1.0 + 0.2 * sin(t * 0.7 + id));
	vec3 q = rad * (cos(ang) * u + (0.5 + 0.5 * g) * sin(ang) * v);
	q += wander * s * vec3(
			sin(s * 3.1 + t * 0.6 + id * 7.0),
			sin(s * 2.7 - t * 0.5 + id * 5.0 + 2.0),
			cos(s * 3.4 + t * 0.45 + id * 3.0));
	q *= mix(1.0, 1.0 - flow_narrow, flow * s);
	q.y -= decay * decay_droop * s * s;
	if (surface_root_radius > 0.0) {
		float longitude = id * 2.399 + root_angle;
		float latitude = h * 1.65 - 0.825;
		vec3 anchor = surface_root_radius * vec3(cos(longitude) * cos(latitude),
				sin(latitude), sin(longitude) * cos(latitude));
		q = mix(anchor, q, smoothstep(0.0, 0.48, s));
	}
	// След и цели заданы в мировых метрах. Масштабируем только сами витки.
	q *= visual_scale;
	vec3 drift = path_at(s * s * drag * (0.6 + 0.4 * h)) + q;
	vec3 toward = pull.xyz * s + q * sin(s * PI) * 0.58;
	return mix(drift, toward, pull.w * smoothstep(0.10, 0.90, s));
}


void vertex() {
	float id = float(INSTANCE_ID);
	float s = UV.y;
	vec4 pull = attraction[INSTANCE_ID % THREAD_COUNT];
	v_pull = pull.w;
	float phase = fract(TIME * mix(0.18, 0.42, hash(id + 74.2)) + hash(id + 23.4));
	v_presence = smoothstep(0.03, 0.22, phase) * (1.0 - smoothstep(0.62, 0.87, phase));
	vec3 local_point = thread_point(id, s, TIME, pull, v_presence);
	vec3 p = MODEL_MATRIX[3].xyz + local_point;
	vec3 tangent = thread_point(id, s + 0.02, TIME, pull, v_presence) - local_point;
	vec3 to_camera = CAMERA_POSITION_WORLD - p;
	float distance_to_camera = length(to_camera);
	// Лента лицом к камере: поперёк и касательной, и взгляда. Добавка — на случай,
	// когда волокно смотрит точно в объектив и произведение обнуляется.
	vec3 side = normalize(cross(tangent, to_camera) + vec3(0.0, 1e-6, 0.0));
	float w = width * visual_scale * mix(1.0, 0.25, s);
	// abs: под Vulkan ось Y проекции перевёрнута, и размер пикселя вышел бы отрицательным.
	float pixel = 2.0 * distance_to_camera / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	float w_min = min_pixels * pixel;
	v_thin = clamp(w / w_min, 0.0, 1.0);
	p += side * (UV.x - 0.5) * max(w, w_min);
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
	v_along = s;
	v_id = id;
}


void fragment() {
	float across = abs(UV.x * 2.0 - 1.0);
	float line = pow(1.0 - across, 2.0);
	float live = smoothstep(decay * decay_cull - 0.1, decay * decay_cull + 0.05, hash(v_id + 9.1));
	float pulse = 1.0 - pulse_amount
			+ pulse_amount * pow(0.5 + 0.5 * sin(v_along * 14.0 - TIME * pulse_speed + v_id * 1.7), 3.0);
	float fade = (1.0 - v_along) * (1.0 - v_along * 0.3);
	fade = mix(fade, 1.0 - smoothstep(0.73, 1.0, v_along), v_pull * 0.68);
	float root_visibility = mix(1.0, smoothstep(0.04, max(root_fade, 0.05), v_along), step(0.01, root_fade));
	// На исходе волокно рвётся на отрезки.
	float torn = mix(1.0, smoothstep(0.35, 0.6, 0.5 + 0.5 * sin(v_along * 40.0 + v_id * 11.0 + TIME * 2.0)), decay * 0.7);
	ALBEDO = mix(color_root, color_tip, v_along) * energy;
	ALPHA = line * pulse * fade * root_visibility * live * torn * v_thin * v_presence * (1.0 - decay_fade * decay);
}
