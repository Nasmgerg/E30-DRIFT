shader_type spatial;
render_mode cull_disabled, specular_disabled;
// Grass tufts of the Ultra level: wind sway, colours of terrain.gdshader, and light
// shining through the blades when the low sun is behind them.

uniform vec3 base_color : source_color = vec3(0.11, 0.17, 0.06);
uniform vec3 tip_a : source_color = vec3(0.27, 0.40, 0.12);
uniform vec3 tip_b : source_color = vec3(0.46, 0.44, 0.18);
uniform float wind = 0.09;       // sway of the tips (m)
uniform float fade_start = 55.0; // blades shrink into the ground from here (m)
uniform float fade_end = 85.0;

varying float height;
varying float tint;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	height = UV.y;
	tint = fract(sin(dot(origin.xz, vec2(12.9898, 78.233))) * 43758.5453);
	float far = distance(origin, CAMERA_POSITION_WORLD);
	VERTEX *= 1.0 - smoothstep(fade_start, fade_end, far);
	float gust = sin(TIME * 1.3 + origin.x * 0.11 + origin.z * 0.07) * 0.6 + sin(TIME * 3.1 + origin.x * 0.6 - origin.z * 0.4 + tint * 6.0) * 0.4;
	vec3 push = (vec4(1.0, 0.0, 0.4, 0.0) * MODEL_MATRIX).xyz;
	VERTEX += normalize(push) * gust * wind * height * height;
	// lit like the ground they stand on, not like thin cards
	NORMAL = normalize((vec4(0.0, 1.0, 0.0, 0.0) * MODEL_MATRIX).xyz);
}

void fragment() {
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	vec3 tip = mix(tip_a, tip_b, tint * tint);
	ALBEDO = mix(base_color, tip, height);
	AO = mix(0.6, 1.0, height);
	ROUGHNESS = 1.0;
}

void light() {
	// The upper part of the blades catches the low sun from any side, and glows when
	// the camera looks towards the light through them.
	float top = max(dot(NORMAL, LIGHT), 0.0);
	float through = pow(max(dot(VIEW, -LIGHT), 0.0), 4.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (top + height * (0.30 + 0.9 * through)) / PI;
}
