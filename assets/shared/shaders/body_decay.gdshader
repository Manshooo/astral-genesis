shader_type spatial;
render_mode cull_disabled;

#include "res://src/entities/player/soul_palette.gdshaderinc"

uniform sampler2D albedo_tex : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform vec3 soul_light : source_color = SOUL_LIGHT;
uniform vec3 soul_thread : source_color = SOUL_THREAD;
uniform vec3 soul_ember : source_color = SOUL_EMBER;
uniform vec2 uv_scale = vec2(1.0);
uniform vec2 uv_offset = vec2(0.0);
uniform float roughness : hint_range(0.0, 1.0) = 0.85;
uniform float metalness : hint_range(0.0, 1.0) = 0.0;

instance uniform float decay_progress : instance_index(8) = 0.0;
instance uniform int decay_concept : instance_index(9) = 0;
instance uniform vec2 decay_height : instance_index(10) = vec2(0.0, 1.0);

varying vec3 model_point;
varying float body_y;

void vertex() {
	model_point = VERTEX;
	float height = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
	body_y = clamp((height - decay_height.x) / decay_height.y, 0.0, 1.0);
}

float layer_noise(vec3 p) {
	return (texture(noise_tex, p.xy).r + texture(noise_tex, p.yz).r + texture(noise_tex, p.zx).r) / 3.0;
}

void fragment() {
	float threshold;
	float lines;
	float edge_size;
	if (decay_concept == 1) {
		// Разные участки оболочки ломаются почти целиком. Внутри каждого излома остаётся тонкая жила.
		vec3 warp = vec3(layer_noise(model_point * 3.1), layer_noise(model_point * 3.7 + 0.6),
			layer_noise(model_point * 2.8 + 0.25));
		vec3 broken = model_point + (warp - 0.5) * 0.35;
		vec3 grid = vec3(broken.x + broken.y * 0.38, broken.y - broken.z * 0.51,
			broken.z + broken.x * 0.42) * 7.5;
		vec3 cell = floor(grid);
		float shard = fract(sin(dot(cell, vec3(127.1, 311.7, 74.7))) * 43758.5453);
		threshold = mix(shard, body_y, 0.26);
		vec3 face = abs(fract(grid) - 0.5);
		lines = smoothstep(0.40, 0.5, max(face.x, max(face.y, face.z)));
		edge_size = 0.055;
	} else if (decay_concept == 2) {
		// Мягкий подъём от пола с рваным краем, как у осыпающейся ткани.
		float grit = layer_noise(model_point * 6.5);
		threshold = 0.72 * body_y + 0.28 * grit;
		lines = smoothstep(0.50, 0.73, grit);
		edge_size = 0.12;
	} else {
		// Вытянутый вдоль волокон шум дробит силуэт на полосы, исчезающие сверху вниз.
		float fibers = layer_noise(model_point * vec3(9.5, 0.64, 9.5));
		float ragged = layer_noise(model_point * 2.1);
		threshold = 0.55 * (1.0 - body_y) + 0.32 * fibers + 0.13 * ragged;
		lines = smoothstep(0.40, 0.67, fibers);
		edge_size = 0.10;
	}
	float front = threshold - mix(-0.12, 1.02, decay_progress);
	float edge = 1.0 - smoothstep(0.002, edge_size, max(0.0, front));
	float halo = 1.0 - smoothstep(0.025, edge_size * 2.5, max(0.0, front));
	float onset = smoothstep(0.0, 0.15, decay_progress);
	float energy = onset * (0.28 * halo * lines + edge * (0.5 + 0.5 * lines));
	vec3 base = texture(albedo_tex, UV * uv_scale + uv_offset).rgb * albedo_color.rgb;
	vec3 color = mix(soul_ember, soul_thread, halo);
	color = mix(color, soul_light, edge);
	ALBEDO = mix(base, color * 0.43, 0.65 * energy);
	EMISSION = color * energy * 1.65;
	ROUGHNESS = roughness;
	METALLIC = metalness;
	ALPHA = step(0.0, front);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
