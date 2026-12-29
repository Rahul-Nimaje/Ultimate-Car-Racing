shader_type spatial;
render_mode cull_disabled;
// Many plain materials in one draw command. COLOR: square root of the colour, and glow (0 to 8) in alpha.
// UV2: roughness and metallic. Made by tools/flatten.gd.

varying vec4 paint;

void vertex() {
	paint = vec4(COLOR.rgb * COLOR.rgb, COLOR.a * 8.0);
}

void fragment() {
	ALBEDO = paint.rgb;
	EMISSION = paint.rgb * paint.a;
	ROUGHNESS = UV2.x;
	METALLIC = UV2.y;
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
}
