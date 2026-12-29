shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
// Rain that stays around the camera. Each quad's place in the box comes from its colour.

uniform vec3 drift = vec3(0.0, -13.0, 0.0);  // movement of the drops as seen from the camera, m/s
uniform vec3 passed = vec3(0.0);  // the sum of it over time
const vec3 BOX = vec3(22.0, 12.0, 22.0);

varying float fade;

void vertex() {
	vec3 at = mod(COLOR.rgb * BOX + passed, BOX) - BOX * 0.5;
	vec3 fall = normalize(drift);
	vec3 world = CAMERA_POSITION_WORLD + at;
	vec3 side = normalize(cross(fall, at));
	world += side * VERTEX.x + fall * VERTEX.y * (0.35 + length(drift) * 0.018);
	fade = smoothstep(11.0, 5.0, length(at)) * smoothstep(0.8, 2.2, length(at));
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	ALBEDO = vec3(0.62, 0.70, 0.90);
	ALPHA = fade * 0.42 * (1.0 - abs(UV.x * 2.0 - 1.0)) * smoothstep(0.0, 0.4, UV.y);
}
