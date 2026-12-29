// The road. UV.x: metres right of the centre line. UV.y: metres from the start.
// With MIRROR it reflects what is on the screen; without, only sky, shops and signs.

uniform float road_length;
uniform sampler2D asphalt : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bumps : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D roughness_map : repeat_enable, filter_linear_mipmap;
uniform sampler2D signs : source_color, repeat_enable, filter_linear;  // colour of the neon along each side
uniform float daylight = 0.0;
uniform float lamplight = 1.0;
uniform float indoor = 1.0;
uniform float wet = 0.4;
uniform float rush = 0.0;  // speed of the player, in m/s, which smears the surface
#ifdef MIRROR
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D depths : hint_depth_texture, repeat_disable, filter_nearest;
#endif

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1030));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(0.0, 1.0, fract(p));
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x),
			mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float line(float x, float centre, float width) {
	float edge = fwidth(x) + 0.001;
	return 1.0 - smoothstep(width * 0.5, width * 0.5 + edge, abs(x - centre));
}

void fragment() {
	float x = UV.x;
	float s = UV.y;
	vec2 dx = dFdx(UV);
	vec2 dy = dFdy(UV);
	// What passes during one exposure is smeared along the road.
	vec2 along = vec2(0.0, rush * 0.012);
	dy += sign(dy.y + 0.00001) * along;
	float grain = noise(UV * vec2(14.0, 14.0 / (1.0 + rush * 0.3)));
	float puddle = smoothstep(0.62 - wet * 0.45, 0.80 - wet * 0.35, noise(UV * vec2(0.22, 0.07)) * 0.75 + noise(UV * vec2(0.9, 0.3)) * 0.25);
	puddle = max(puddle, wet * 0.55 * step(0.9, wet));
	vec2 tile = UV / 3.0;
	// A second, larger scale hides the repetition.
	vec3 color = textureGrad(asphalt, tile, dx / 3.0, dy / 3.0).rgb * (0.55 + 0.9 * texture(asphalt, tile * 0.13).g);
	color *= mix(mix(0.62, 0.30, puddle), mix(0.88, 0.50, puddle), daylight);
	// Tyres have polished two tracks in each lane; tar fills old cracks.
	float lane = abs(abs(abs(x) - 2.2) - 0.8);
	color *= 1.0 - 0.13 * (1.0 - smoothstep(0.15, 0.6, lane));
	float crack = abs(noise(UV * vec2(0.55, 0.16)) - 0.5) + abs(noise(UV * 1.7) - 0.5) * 0.12;
	color *= 1.0 - 0.35 * (1.0 - smoothstep(0.006, 0.016 + fwidth(crack), crack)) * (1.0 - wet * 0.6);

	float dash = step(fract(s / 9.0), 0.4);
	float worn = 0.62 + 0.38 * grain;
	float white = max(line(abs(x), 4.3, 0.15) * dash, line(abs(x), 8.5, 0.17));
	float yellow = line(abs(x), 0.17, 0.13);
	color = mix(color, vec3(0.70), white * worn);
	color = mix(color, vec3(0.78, 0.46, 0.045), yellow * worn);

	float from_start = min(s, road_length - s);
	if (from_start < 1.6) {
		float check = mod(floor(x / 0.8) + floor((s < 10.0 ? s : s - road_length) / 0.8), 2.0);
		color = mix(vec3(0.02), vec3(0.85), check);
	}
	ALBEDO = color;
	ROUGHNESS = mix(texture(roughness_map, tile).g * 0.85, 0.09, puddle);
	vec3 bump = textureGrad(bumps, tile, dx / 3.0, dy / 3.0).rgb;
	NORMAL_MAP = bump;
	NORMAL_MAP_DEPTH = mix(1.0, 0.12, puddle);
	SPECULAR = 0.6;

	vec3 across = normalize((INV_VIEW_MATRIX * vec4(TANGENT, 0.0)).xyz);
	vec3 view = normalize((INV_VIEW_MATRIX * vec4(-VIEW, 0.0)).xyz);
	vec3 forward = vec3(-across.z, 0.0, across.x);
	// Drops keep the water moving.
	vec2 ripple = vec2(0.0);
	if (wet > 0.9) {
		ripple = vec2(noise(UV * 9.0 + TIME * 5.0), noise(UV * 9.0 - TIME * 4.0 + 7.0)) - 0.5;
	}
	vec2 shake = ((bump.xy - 0.5) * mix(0.09, 0.025, puddle) + ripple * 0.022) / (1.0 + length(VERTEX) * 0.07);
	view.xz += (across.xz * shake.x + forward.xz * shake.y * 0.3);

	// Follow the mirrored view to the building line: shops below, signs above, sky over the roofs.
	float sideways = dot(view, across);
	float reach = (sign(sideways) * 16.0 - x) / (sideways + sign(sideways) * 0.001);
	float height = -view.y * reach;
	float far = s + dot(view, forward) * reach;
	float fresnel = 0.04 + 0.96 * pow(1.0 - clamp(-view.y, 0.0, 1.0), 5.0);
	float shops = smoothstep(0.2, 1.2, height) * (1.0 - smoothstep(3.2, 5.0, height));
	vec4 neon = texture(signs, vec2(far / road_length, sideways > 0.0 ? 0.75 : 0.25));
	float boards = smoothstep(4.0, 7.0, height) * (1.0 - smoothstep(12.0, 19.0, height)) * smoothstep(35.0, 90.0, abs(reach));
	float walls = 1.0 - smoothstep(26.0, 44.0, height);
	vec3 seen = mix(vec3(0.02, 0.02, 0.03), vec3(0.17, 0.17, 0.18), daylight)
			+ vec3(1.0, 0.74, 0.46) * shops * indoor * 0.8 + neon.rgb * neon.a * boards * mix(1.7, 0.3, daylight);
	// At night the captured sky is a street full of lamps, so the dark one is used instead.
	seen = mix(mix(vec3(0.035, 0.035, 0.07), seen, walls), seen, daylight);
	float sure = max(walls, 1.0 - daylight);

#ifdef MIRROR
	vec3 bounced = (VIEW_MATRIX * vec4(reflect(normalize(view), vec3(0.0, 1.0, 0.0)), 0.0)).xyz;
	float reachable = 0.24 + 0.045 * hash(FRAGCOORD.xy);
	for (int i = 0; i < 15; i++) {
		vec3 at = VERTEX + bounced * reachable;
		vec4 clip = PROJECTION_MATRIX * vec4(at, 1.0);
		vec2 spot = clip.xy / clip.w * 0.5 + 0.5;
		if (clip.w < 0.1 || spot.x < 0.0 || spot.x > 1.0 || spot.y > 1.0 || spot.y < 0.0) {
			break;
		}
		float depth = textureLod(depths, spot, 0.0).r;
		vec4 real = INV_PROJECTION_MATRIX * vec4(vec3(spot, depth) * 2.0 - 1.0, 1.0);
		float behind = real.z / real.w - at.z;
		if (behind > 0.0 && behind < 0.30 + reachable * 0.42) {
			vec2 edge = smoothstep(vec2(0.0), vec2(0.08), spot) * (1.0 - smoothstep(vec2(0.92), vec2(1.0), spot));
			seen = mix(seen, min(textureLod(screen, spot, 1.0 + (1.0 - puddle) * 2.0).rgb, vec3(6.0)), edge.x * edge.y);
			sure = max(sure, edge.x * edge.y);
			break;
		}
		reachable *= 1.52;
	}
#endif
	RADIANCE = vec4(seen, sure);
	EMISSION = seen * sure * fresnel * puddle * mix(0.55, 0.12, daylight);
}
