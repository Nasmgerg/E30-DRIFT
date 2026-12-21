shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;
// Cherry blossom cards (F7.2): alpha-cut flower texture, normals bent away from the
// crown centre so the flat cards shade like one soft round crown, light shining
// through from behind, and a slow sway.

uniform sampler2D blossom_tex : source_color, filter_linear_mipmap_anisotropic;
uniform vec3 crown_centre = vec3(0.0, 3.6, 0.0);
uniform float sway = 0.05;
varying vec3 crown_normal;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.x += sin(TIME * 1.1 + w.x * 0.4 + w.y) * sway;
	VERTEX.z += cos(TIME * 0.9 + w.z * 0.4 + w.y) * sway;
	crown_normal = normalize((MODELVIEW_MATRIX * vec4(VERTEX - crown_centre, 0.0)).xyz);
}

void fragment() {
	vec4 t = texture(blossom_tex, UV);
	ALBEDO = t.rgb * vec3(0.95, 0.86, 0.9);
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	NORMAL = normalize(crown_normal);
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
	BACKLIGHT = vec3(0.35, 0.22, 0.26);
}
