shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, blend_add;

#include "soul_palette.gdshaderinc"

uniform vec3 warm : source_color = SOUL_EMBER;
uniform vec3 pale : source_color = SOUL_LIGHT;

instance uniform vec4 contact_a : instance_index(5);
instance uniform vec4 contact_b : instance_index(6);
instance uniform vec4 contact_c : instance_index(7);

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float light_at(vec4 contact) {
	float radius = length(world_position - contact.xyz);
	return contact.w * (1.0 - smoothstep(0.045, 0.29, radius));
}

void fragment() {
	float light = max(light_at(contact_a), max(light_at(contact_b), light_at(contact_c)));
	ALBEDO = mix(warm, pale, smoothstep(0.05, 0.85, light));
	EMISSION = ALBEDO * light * 1.4;
	ALPHA = light * 0.7;
}
