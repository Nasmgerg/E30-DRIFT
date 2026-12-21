shader_type sky;
// Sunset panorama baked from the Blender render scene (F7.3), with two fixes for
// real-time use:
// - the render's horizon glow also fills everything below the horizon; as ambient
//   light that lit the car, trees and ground from below, so the lower half is
//   replaced by a dark ground colour;
// - the light the sky gives (ambient, reflections) is set apart from how bright it looks.

uniform sampler2D panorama : filter_linear, hint_default_black;
uniform float sky_energy = 0.3;
uniform float light_energy = 0.3;
uniform vec3 ground_color : source_color = vec3(0.10, 0.06, 0.04);
uniform float max_luminance = 12.0;

void sky() {
	vec3 c = textureLod(panorama, SKY_COORDS, 0.0).rgb;
	float l = max(c.r, max(c.g, c.b));
	c *= min(1.0, max_luminance / max(l, 0.0001));
	c = mix(ground_color, c, smoothstep(-0.03, 0.0, EYEDIR.y));
	COLOR = c * (AT_CUBEMAP_PASS ? light_energy : sky_energy);
}
