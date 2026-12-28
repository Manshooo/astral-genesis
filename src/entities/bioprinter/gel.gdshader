// Густой гель. Границы порции движутся от сопла к срезу тела.
shader_type spatial;
instance uniform float flow = 0.0;
instance uniform vec3 liquid = vec3(0.0);
varying float travel;
varying float wet;

void vertex() {
	float span = length(MODEL_MATRIX[1].xyz);
	float t = mix(liquid.x, max(liquid.x, liquid.y), VERTEX.y + 0.5);
	float d = t * span;
	float impact = smoothstep(0.96, 1.0, liquid.y);
	float end_dist = (liquid.y - t) * span;
	float start_dist = (t - liquid.x) * span;
	float nose = 1.0 - smoothstep(0.0, 0.032, end_dist);
	float neck = smoothstep(0.0, 0.032, d);
	float phase = d * 39.0 - liquid.z * 19.0;
	float ripple = sin(phase) + 0.49 * sin(phase * 2.37 + 0.8 * sin(liquid.z * 7.0));
	float radius = mix(0.54, 0.94 + 0.075 * ripple, neck);
	float pool = 1.0 - smoothstep(0.0, 0.021, abs(end_dist - 0.008));
	radius += mix(0.6 * nose, (0.73 + 0.13 * ripple) * pool, impact);
	// Свободные концы округляются. При полном напоре струя непрерывна.
	float cap = min(liquid.x > 0.0 ? start_dist : 1.0, liquid.y < 1.0 ? end_dist : 1.0);
	float round_end = clamp(cap / 0.014, 0.0, 1.0);
	radius *= sqrt(round_end * (2.0 - round_end)) * sqrt(flow);
	VERTEX.xz *= radius;
	VERTEX.y = t - 0.5;
	float bend = 4.0 * t * (1.0 - t);
	VERTEX.x += bend * (0.009 + 0.0013 * ripple);
	VERTEX.z += bend * (0.006 + 0.001 * sin(phase * 1.7));
	travel = phase;
	wet = nose * impact;
}

void fragment() {
	// Продольные отражения боковых ламп на подвижной поверхности.
	float wave = sin(travel + 0.7 * sin(travel * 1.8 + UV.x * 6.283));
	float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = edge * edge;
	float streak = dot(NORMAL, normalize(vec3(0.16, 0.66, 0.73))) + 0.07 * wave;
	float gloss = smoothstep(0.87, 1.0, streak) * (0.68 + 0.32 * sin(travel * 1.37));
	ALBEDO = vec3(0.66, 0.112, 0.032) * (0.9 + 0.1 * wave);
	ROUGHNESS = 0.21;
	SPECULAR = 0.55;
	EMISSION = vec3(1.0, 0.225, 0.055) * (0.31 + 0.1 * wave + 0.56 * rim + 0.4 * wet)
		+ vec3(1.0, 0.82, 0.61) * gloss * 1.35;
}
