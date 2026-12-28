// Сферический сгусток для витрины. [[Облик БФЖ]].
shader_type spatial;
// Копия экрана уже содержит туман. Повторное применение затемнило бы фон.
render_mode blend_mix, depth_draw_never, cull_back, shadows_disabled, specular_disabled, fog_disabled;

#include "soul_palette.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;

uniform float field_radius : hint_range(0.1, 1.0, 0.01) = 0.72;
uniform float ring_radius : hint_range(0.05, 0.5, 0.01) = 0.27;
uniform float magnification : hint_range(0.0, 0.9, 0.01) = 0.64;
uniform float ripple_strength : hint_range(0.0, 0.15, 0.005) = 0.075;
uniform float dispersion : hint_range(0.0, 0.35, 0.01) = 0.16;
uniform vec3 energy_color : source_color = SOUL_LIGHT;
uniform float energy_gain : hint_range(0.0, 3.0, 0.01) = 0.68;
uniform float interior_gain : hint_range(0.0, 0.5, 0.005) = 0.17;
uniform float swirl_speed : hint_range(0.0, 3.0, 0.01) = 0.65;

instance uniform float decay = 0.0;
instance uniform vec3 travel = vec3(0.0);
instance uniform vec3 travel_offset = vec3(0.0);
instance uniform float transfer_size = 1.0;
instance uniform vec3 transfer_axis = vec3(0.0);

varying vec3 center_view;


float band(float distance_to_band, float width) {
	float x = distance_to_band / width;
	return exp2(-x * x * 2.0);
}


float grain(vec2 p, float time) {
	vec2 cell = floor(p);
	vec2 within = fract(p);
	float light = 0.0;
	// Соседние ячейки позволяют крупинкам пересекать границы сетки.
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 neighbor = vec2(float(x), float(y));
			vec2 id = cell + neighbor;
			vec3 seed = fract(sin(vec3(dot(id, vec2(17.1, 61.7)),
					dot(id, vec2(51.3, 13.7)), dot(id, vec2(31.9, 47.3)))) * 4375.58);
			float phase = seed.z * TAU;
			vec2 orbit = 0.22 * vec2(cos(time * (2.5 + seed.x) + phase),
					sin(time * (2.0 + seed.y) + phase));
			vec2 offset = within - (neighbor + seed.xy + orbit);
			float size = mix(0.10, 0.25, seed.z);
			float glow = 1.0 - smoothstep(size * 0.2, size, length(offset));
			float flicker = 0.65 + 0.35 * sin(time * 3.8 + phase);
			light = max(light, glow * flicker * smoothstep(0.15, 0.4, seed.z));
		}
	}
	return light;
}


void vertex() {
	center_view = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
}


float scene_z(vec2 uv, mat4 inv_projection) {
	float depth = textureLod(depth_tex, uv, 0.0).r;
	vec4 point = inv_projection * vec4(uv * 2.0 - 1.0, depth, 1.0);
	return point.z / max(point.w, 0.000001);
}


vec2 refracted_uv(vec2 uv, vec2 offset, float surface_z, mat4 inv_projection) {
	vec2 shifted = clamp(uv - offset, vec2(0.0), vec2(1.0));
	// Каналы проверяются отдельно, поскольку могут попасть по разные стороны силуэта.
	float behind = smoothstep(0.0, 0.12, surface_z - scene_z(shifted, inv_projection));
	return mix(uv, shifted, behind);
}


void fragment() {
	vec3 ray = -VIEW;
	vec3 entry_to_center = center_view - VERTEX;
	vec3 closest = VERTEX + ray * dot(entry_to_center, ray);
	vec3 radial = (closest - center_view) / transfer_size;
	vec3 stretch = mat3(VIEW_MATRIX) * transfer_axis;
	radial -= stretch * dot(radial, stretch) / max(length(stretch), 0.001);
	float radius = length(radial);
	float ring_r = min(ring_radius, field_radius * 0.74);
	float r = radius / ring_r;
	float time = TIME * swirl_speed;
	float angle = atan(radial.y, radial.x + 0.000001);
	float weak = 1.0 - decay * (0.68 + 0.14 * sin(time * 19.0));
	float field_r = radius / field_radius;
	float wave = sin(3.0 * angle + 7.5 * field_r - time * 2.2);
	float lobe = field_r + 0.065 * wave * smoothstep(0.0, 0.5, field_r);
	float glass = 1.0 - smoothstep(0.52, 0.93, lobe);
	float outer = smoothstep(0.35, 0.60, field_r) * (1.0 - smoothstep(0.72, 0.97, field_r));
	vec2 tangent = vec2(-radial.y, radial.x);
	vec2 bend = radial.xy * magnification * glass
			+ (radial.xy * wave + tangent * cos(2.0 * angle - time * 1.7)) * ripple_strength * outer;
	vec2 projection = vec2(PROJECTION_MATRIX[0][0], PROJECTION_MATRIX[1][1])
			* 0.5 / max(-center_view.z, 0.05);
	vec2 offset = bend * projection * weak * transfer_size;
	vec2 red_uv = refracted_uv(SCREEN_UV, offset * (1.0 - dispersion), VERTEX.z, INV_PROJECTION_MATRIX);
	vec2 green_uv = refracted_uv(SCREEN_UV, offset, VERTEX.z, INV_PROJECTION_MATRIX);
	vec2 blue_uv = refracted_uv(SCREEN_UV, offset * (1.0 + dispersion), VERTEX.z, INV_PROJECTION_MATRIX);
	vec3 background = vec3(textureLod(screen_tex, red_uv, 0.0).r,
			textureLod(screen_tex, green_uv, 0.0).g, textureLod(screen_tex, blue_uv, 0.0).b);

	float surge = pow(0.5 + 0.5 * cos(2.0 * angle - time * 3.0), 3.0);
	float crest = sin(5.0 * angle - time * 2.6);
	float primary = band(r - (1.0 + 0.09 * crest), 0.15) * (0.05 + 0.95 * surge);
	float secondary = band(r - (1.20 + 0.10 * sin(3.0 * angle - time * 2.1)), 0.16)
			* pow(0.5 + 0.5 * sin(3.0 * angle - time * 3.1 + 1.0), 4.0);
	float halo = band(r - (1.10 + 0.075 * crest), 0.32) * (0.04 + surge * 0.14);
	float gain = (primary + secondary * 0.64 + halo) * energy_gain * weak;

	// Проекция центра переносит экранный рисунок вместе со сферой.
	float chord = sqrt(max(0.0, 1.0 - r * r));
	vec4 center_clip = PROJECTION_MATRIX * vec4(center_view, 1.0);
	vec2 center_uv = center_clip.xy / max(center_clip.w, 0.0001) * 0.5 + 0.5;
	vec2 screen_pixels = (SCREEN_UV - center_uv) * VIEWPORT_SIZE;
	float projected_radius = ring_r * transfer_size * abs(projection.y) * VIEWPORT_SIZE.y;
	float grain_scale = clamp(projected_radius / 46.0, 0.8, 3.5);
	vec2 p = screen_pixels / (7.0 * grain_scale);
	vec2 screen_axis = normalize(projection);
	vec2 wake = (VIEW_MATRIX * vec4(travel, 0.0)).xy * screen_axis;
	vec2 drift = (VIEW_MATRIX * vec4(travel_offset, 0.0)).xy * screen_axis;
	p += wake * (0.8 + 0.5 * chord);
	float twist = time * 1.65 + length(p) * 0.18;
	mat2 rotation = mat2(vec2(cos(twist), sin(twist)), vec2(-sin(twist), cos(twist)));
	vec2 flow = rotation * p;
	flow += 0.6 * sin(flow.yx * 0.85 + time * vec2(2.2, -1.7));
	// Разная глубина хорд смещает слои при облёте и меняет их видимый масштаб.
	vec2 parallax = (VIEW_MATRIX * vec4(0.43, 0.65, -0.62, 0.0)).xy * screen_axis * chord * 2.4;
	vec2 rotated_drift = rotation * drift;
	float front = grain((flow + rotated_drift * 5.2) * 0.78 + parallax + time * vec2(0.5, 0.85), time);
	float back = grain((flow + rotated_drift * 2.6).yx * vec2(-1.18, 1.18) - parallax
			+ vec2(4.1, 7.3) + time * vec2(-0.75, 0.31), time + 2.7);
	vec3 front_normal = radial / ring_r - ray * chord;
	vec3 world_normal = (INV_VIEW_MATRIX * vec4(front_normal, 0.0)).xyz;
	float cloud = 0.5 + 0.5 * sin(dot(world_normal, vec3(4.3, 5.8, 3.1)) + time * 1.2
			+ 0.55 * sin(dot(world_normal, vec3(-7.2, 2.4, 5.3)) - time));
	float mist = chord * (0.08 + 0.16 * cloud);
	vec3 interior = (vec3(1.0, 0.92, 0.76) * (mist + chord * front * 1.25)
			+ vec3(0.65, 0.73, 0.81) * chord * chord * back * 0.68) * interior_gain * weak;
	ALBEDO = vec3(0.0);
	// Копия экрана не содержит стекло. Подмешиваем только разницу от преломления
	// и свечение, оставляя уже нарисованный оттенок стекла под линзой.
	vec3 original = textureLod(screen_tex, SCREEN_UV, 0.0).rgb;
	vec3 target = background + energy_color * (gain + interior);
	vec3 darkening = (original - target) / max(original, vec3(0.0001));
	float opacity = clamp(max(max(darkening.r, darkening.g), darkening.b), 0.125, 1.0);
	EMISSION = max(target - original * (1.0 - opacity), vec3(0.0)) * EXPOSURE / opacity;
	ALPHA = opacity * (1.0 - smoothstep(0.74, 0.97, field_r));
}
