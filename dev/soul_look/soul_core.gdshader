// Ядро облика БФЖ «Нити» для витрины: светящаяся точка-билборд, из которой
// расходятся волокна (soul_threads.gdshader). На исходе запаса тускнеет и
// мерцает. [[Облик БФЖ]].
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec3 color : source_color = vec3(0.9, 1.0, 1.0);
uniform float energy : hint_range(0.0, 12.0, 0.05) = 4.0;
// Доля радиуса, занятая плотной серединой; остальное — ореол.
uniform float tightness : hint_range(0.005, 0.5, 0.005) = 0.06;
uniform float decay_fade : hint_range(0.0, 1.0, 0.01) = 0.5;
uniform float decay_flicker : hint_range(0.0, 1.0, 0.01) = 0.35;
instance uniform float decay = 0.0;


void vertex() {
	// Билборд: оси камеры, место — своё.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3])
			* mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
			vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}


void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float glow = tightness / (r * r + tightness) * pow(max(1.0 - r, 0.0), 2.0);
	float flicker = 1.0 - decay * decay_flicker * (0.5 + 0.5 * sin(TIME * 23.0) * sin(TIME * 7.3));
	ALBEDO = color * energy;
	ALPHA = glow * flicker * (1.0 - decay_fade * decay);
}
