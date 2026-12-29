shader_type spatial;
render_mode unshaded;

uniform sampler2D designs : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float daylight = 0.0;

varying flat float pick;
varying vec2 on;
varying float face;

void vertex() {
	pick = floor(INSTANCE_CUSTOM.x + 0.5);
	face = abs(NORMAL.z);
	on = vec2((VERTEX.x * sign(NORMAL.z)) / 1.7 + 0.5, 0.5 - VERTEX.y / 6.8);
}

void fragment() {
	if (face < 0.5) {
		ALBEDO = vec3(0.02);
	} else {
		vec3 seen = texture(designs, vec2((pick + clamp(on.x, 0.01, 0.99)) / 8.0, on.y)).rgb;
		ALBEDO = seen * mix(1.9, 0.75, daylight);
	}
}
