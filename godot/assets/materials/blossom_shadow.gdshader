shader_type spatial;
render_mode cull_disabled, unshaded;
// Blossom cards in the shadow maps only: the same cut-out and sway as blossom.gdshader,
// without the anisotropic filter, which costs a lot there and shows nothing.

uniform sampler2D blossom_tex : source_color, filter_linear_mipmap;
uniform float sway = 0.05;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.x += sin(TIME * 1.1 + w.x * 0.4 + w.y) * sway;
	VERTEX.z += cos(TIME * 0.9 + w.z * 0.4 + w.y) * sway;
}

void fragment() {
	ALPHA = texture(blossom_tex, UV).a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
}
