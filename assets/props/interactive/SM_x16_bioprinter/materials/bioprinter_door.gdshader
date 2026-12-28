// Ламинированная дверь биопринтера. Следы пыли привязаны к самой створке.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, specular_schlick_ggx;

uniform vec4 tint : source_color = vec4(0.61, 0.74, 0.78, 0.078);
uniform float edge_opacity : hint_range(0.0, 1.0) = 0.51;
uniform float film : hint_range(0.0, 1.0) = 0.26;
uniform sampler2D residue : repeat_enable, filter_linear_mipmap;
uniform vec2 half_size = vec2(0.947, 1.397);

varying vec2 pane;

void vertex() {
	pane = VERTEX.xy;
}

void fragment() {
	vec2 to_frame = half_size - abs(pane);
	float rim = 1.0 - smoothstep(0.02, 0.09, min(to_frame.x, to_frame.y));
	float sill = 1.0 - smoothstep(0.0, 0.32, pane.y + half_size.y);
	float haze = texture(residue, pane * vec2(0.76, 0.51)).r;
	float run = texture(residue, pane * vec2(2.6, 0.18)).r;
	float dust = film * (rim + sill * 0.6 + 0.08) * smoothstep(0.26, 0.73, haze * 0.65 + run * 0.35);
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	ALBEDO = mix(tint.rgb, vec3(0.32, 0.26, 0.19), dust);
	SPECULAR = 0.66;
	ROUGHNESS = 0.105 + 0.58 * dust;
	ALPHA = clamp(tint.a + edge_opacity * fresnel + dust, 0.0, 1.0);
}
