shader_type spatial;
render_mode cull_back;
// Printed cloth at the start line. COLOR.r is how freely that corner moves in the wind, COLOR.g is 1 on
// the back of a cloth, which has to move along with its front.

uniform sampler2D print : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float lamplight = 1.0;

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX += NORMAL * sin(TIME * 4.0 + at.x * 1.1 + at.z * 0.9 + at.y * 1.7) * 0.16 * COLOR.r * (1.0 - 2.0 * COLOR.g);
}

void fragment() {
	vec3 paint = texture(print, UV).rgb;
	ALBEDO = paint * 0.85;
	ROUGHNESS = 0.85;
	SPECULAR = 0.15;
	EMISSION = paint * mix(0.12, 0.62, lamplight);
}
