shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_add;

#include "soul_palette.gdshaderinc"

uniform vec3 pale : source_color = SOUL_LIGHT;
uniform vec3 warm : source_color = SOUL_EMBER;
instance uniform int decay_concept : instance_index(9) = 0;

void vertex() {
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(INV_VIEW_MATRIX[0].xyz * size.x, 0.0),
		vec4(INV_VIEW_MATRIX[1].xyz * size.y, 0.0), vec4(INV_VIEW_MATRIX[2].xyz * size.z, 0.0),
		MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float profile;
	if (decay_concept == 1) {
		profile = 1.0 - smoothstep(0.52, 0.72, abs(p.x + p.y * 0.3) + abs(p.y) * 0.8);
	} else if (decay_concept == 2) {
		profile = pow(max(0.0, 1.0 - length(p)), 2.7);
	} else {
		p.x += 0.10 * sin(p.y * 4.0);
		profile = (1.0 - smoothstep(0.045, 0.28, abs(p.x))) * (1.0 - p.y * p.y);
	}
	ALBEDO = mix(warm, pale, profile);
	EMISSION = ALBEDO * (0.35 + 1.1 * profile);
	ALPHA = profile * COLOR.a * 0.68;
}
