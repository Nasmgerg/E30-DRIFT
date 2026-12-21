shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_opaque;
// Lamp lenses of the E30 (F2.6): one mesh surface holds the round headlight glasses,
// the front indicators and the rear clusters. The colour texture tells them apart:
// white = clear glass, red / orange = coloured plastic. Rear red segments light up
// (tail light always, brake light on top), driven by scripts/fx/car_lights.gd.

uniform sampler2D lens_color : source_color, filter_linear_mipmap;
uniform sampler2D lens_normal : hint_normal, filter_linear_mipmap;
uniform float tail_energy = 0.2;
uniform float brake_energy = 0.95;
uniform float brake = 0.0;

varying float rear;

void vertex() {
	rear = step(0.0, VERTEX.z);   // the car faces -Z
}

void fragment() {
	vec3 tex = texture(lens_color, UV).rgb;
	float hi = max(tex.r, max(tex.g, tex.b));
	float lo = min(tex.r, min(tex.g, tex.b));
	float clear = (1.0 - smoothstep(0.1, 0.4, (hi - lo) / max(hi, 0.001))) * step(0.02, hi);
	float red = (1.0 - clear) * (1.0 - smoothstep(0.25, 0.4, tex.g / max(tex.r, 0.001)));
	float glass = clear * (1.0 - rear);
	ALBEDO = mix(tex * 0.8, vec3(0.9), clear * rear);
	ALBEDO = mix(ALBEDO, vec3(0.02), glass);
	ALPHA = mix(mix(0.93, 0.75, clear), 0.12, glass);
	NORMAL_MAP = texture(lens_normal, UV).rgb;
	NORMAL_MAP_DEPTH = 0.6;
	ROUGHNESS = 0.12;
	METALLIC = 0.0;
	SPECULAR = 0.6;
	EMISSION = tex * mix(vec3(1.0, 0.35, 0.25), vec3(1.0, 0.0, 0.0), brake) * red * rear * (tail_energy + brake * brake_energy);
}
