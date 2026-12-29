shader_type spatial;
render_mode cull_disabled;
// Parked cars. COLOR.a: 1 on paint, which takes the colour in INSTANCE_CUSTOM. COLOR.rgb otherwise; UV2: roughness, glow.

uniform float daylight = 0.0;
uniform float lamplight = 1.0;

varying vec4 look;
varying vec3 coat;

void vertex() {
	look = COLOR;
	coat = INSTANCE_CUSTOM.rgb;
}

void fragment() {
	ALBEDO = mix(look.rgb, coat, look.a);
	ROUGHNESS = UV2.x;
	METALLIC = 0.25 * look.a;
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	EMISSION = ALBEDO * (vec3(1.0, 0.7, 0.4) * 0.35 * lamplight + UV2.y);
}
