// След души для шейдеров облика на витрине: волокна (soul_threads.gdshader) и
// марево (soul_haze.gdshader) тянутся по одному следу, его ставит soul_threads.gd.
// [[Облик БФЖ]].

// Размер массива следа; тот же у soul_threads.gd.
const int PATH_SAMPLES = 32;

// След души в мире: 0 — сейчас, последний — самый старый.
uniform vec3 path[PATH_SAMPLES];
// 0 — душа стоит, 1 — летит.
uniform float flow = 0.0;


vec3 path_at(float age) {
	float f = clamp(age, 0.0, 1.0) * float(PATH_SAMPLES - 1);
	int i = min(int(f), PATH_SAMPLES - 2);
	return mix(path[i], path[i + 1], f - float(i));
}
