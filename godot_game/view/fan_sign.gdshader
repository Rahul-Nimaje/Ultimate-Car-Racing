shader_type spatial;
render_mode cull_disabled;
// Home-made sign with the racer's name, waved above the crowd. COLOR.r is 1 on the board and 0 on the
// stick. INSTANCE_CUSTOM: x which design, y when the waving starts, z brightness.

uniform sampler2D designs : source_color, filter_linear_mipmap_anisotropic, repeat_disable;

uniform float lamplight = 1.0;

varying float board;
varying float light;

void vertex() {
	board = COLOR.r;
	light = INSTANCE_CUSTOM.z;
	float beat = TIME * 5.0 + INSTANCE_CUSTOM.y * 6.28;
	float lean = sin(beat) * 0.13;
	// Swings about the hands and hops with the arms.
	vec2 arm = VERTEX.xy - vec2(0.0, 1.35);
	VERTEX.xy = vec2(0.0, 1.35) + mat2(vec2(cos(lean), sin(lean)), vec2(-sin(lean), cos(lean))) * arm;
	VERTEX.y += abs(sin(beat)) * 0.07;
	UV.x = (UV.x + floor(INSTANCE_CUSTOM.x * 4.0 + 0.5)) / 4.0;
}

void fragment() {
	vec3 paint = texture(designs, UV).rgb;
	if (board < 0.5) {
		paint = vec3(0.30, 0.18, 0.09);
	} else if (!FRONT_FACING) {
		paint = vec3(0.34, 0.24, 0.15);
	}
	ALBEDO = paint * 0.8;
	ROUGHNESS = 0.9;
	SPECULAR = 0.1;
	EMISSION = paint * vec3(1.0, 0.88, 0.72) * light * mix(0.3, 1.0, lamplight);
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
}
