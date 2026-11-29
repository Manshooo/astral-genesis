shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_add;

#include "soul_palette.gdshaderinc"

uniform vec3 core_color : source_color = SOUL_LIGHT;
uniform vec3 thread_color : source_color = SOUL_THREAD;

void fragment() {
	float cross_section = 1.0 - abs(UV.y * 2.0 - 1.0);
	float strand = smoothstep(0.0, 0.55, cross_section);
	ALBEDO = mix(thread_color, core_color, cross_section);
	EMISSION = ALBEDO * (0.45 + 2.2 * COLOR.r);
	ALPHA = strand * COLOR.a;
}
