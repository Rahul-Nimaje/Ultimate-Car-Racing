shader_type spatial;
render_mode cull_disabled;
// Spectator whose recorded motion is read from a texture (see tools/bake_people.gd), so hundreds can
// move without any skeletons. INSTANCE_CUSTOM: x where in the loop to start, y speed, z brightness.

uniform sampler2D motion : filter_nearest, repeat_disable;
uniform sampler2D skin : source_color, filter_linear_mipmap;
uniform float fps = 15.0;
uniform float lamplight = 1.0;

varying float light;

void vertex() {
	int frames = textureSize(motion, 0).y / 2;
	float now = (TIME * fps * INSTANCE_CUSTOM.y) + INSTANCE_CUSTOM.x * float(frames);
	int a = int(now) % frames;
	int b = (a + 1) % frames;
	float t = fract(now);
	VERTEX = mix(texelFetch(motion, ivec2(VERTEX_ID, a), 0).xyz, texelFetch(motion, ivec2(VERTEX_ID, b), 0).xyz, t);
	NORMAL = normalize(mix(texelFetch(motion, ivec2(VERTEX_ID, frames + a), 0).xyz, texelFetch(motion, ivec2(VERTEX_ID, frames + b), 0).xyz, t));
	light = INSTANCE_CUSTOM.z;
}

void fragment() {
	vec4 seen = texture(skin, UV);
	if (seen.a < 0.45) {
		discard;
	}
	ALBEDO = seen.rgb * 0.9;
	ROUGHNESS = 0.8;
	SPECULAR = 0.25;
	// Street and shop light, which is painted rather than real beyond the nearest lamps.
	vec3 up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	EMISSION = seen.rgb * vec3(1.0, 0.78, 0.54) * light * mix(0.25, 1.0, lamplight) * (0.65 + 0.35 * up.y);
}
