// Дымка из верхней решётки на задней стенке камеры.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D wisps : repeat_enable, filter_linear_mipmap;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX *= mat4(vec4(length(MODEL_MATRIX[0].xyz),0.,0.,0.),vec4(0.,length(MODEL_MATRIX[1].xyz),0.,0.),vec4(0.,0.,1.,0.),vec4(0.,0.,0.,1.));
}
void fragment() {
	vec2 uv = UV + vec2(COLOR.r * 0.6, -COLOR.g - TIME * 0.11);
	float billow = texture(wisps, uv).r;
	float edge = 1.0 - smoothstep(0.05, 0.5, length(UV - 0.5));
	ALBEDO = vec3(0.51, 0.62, 0.65);
	ALPHA = COLOR.a * edge * billow * 0.32;
}
