shader_type spatial;
// Terrain and grass verges (F7.1): grass on flat ground, dry earth and rock on
// steep slopes, triplanar noise so no UVs are needed. Colours tuned for the
// sunset look of the render scene.

uniform vec3 grass_a : source_color = vec3(0.13, 0.21, 0.07);
uniform vec3 grass_b : source_color = vec3(0.21, 0.27, 0.10);
uniform vec3 earth : source_color = vec3(0.24, 0.19, 0.13);
uniform vec3 rock : source_color = vec3(0.30, 0.28, 0.26);
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float noise_scale = 0.07;

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float tri_noise(vec3 p, vec3 n) {
	vec3 w = abs(n);
	w /= (w.x + w.y + w.z);
	float a = texture(noise_tex, p.zy * noise_scale).r;
	float b = texture(noise_tex, p.xz * noise_scale).r;
	float c = texture(noise_tex, p.xy * noise_scale).r;
	return a * w.x + b * w.y + c * w.z;
}

void fragment() {
	float n = tri_noise(world_pos, world_normal);
	float n2 = tri_noise(world_pos * 4.1, world_normal);
	float slope = 1.0 - clamp(world_normal.y, 0.0, 1.0);
	vec3 grass = mix(grass_a, grass_b, n);
	vec3 col = mix(grass, earth, smoothstep(0.25, 0.45, slope + (n2 - 0.5) * 0.15));
	col = mix(col, rock, smoothstep(0.5, 0.75, slope + (n - 0.5) * 0.2));
	ALBEDO = col * (0.85 + 0.3 * n2);
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
}
