shader_type spatial;
// Metallic car paint under clear lacquer. The lacquer mirrors the night capture and, on top of it,
// the actual street: lamps overhead and lit windows along the sides slide over the car as it drives.

uniform vec3 paint : source_color = vec3(0.6, 0.02, 0.04);
uniform float daylight = 0.0;
uniform float street = 1.0;  // 0 in the garage, where there is no street to mirror

// Nearest street lamps, set by City. Ordinary rather than global ones, because those reserve more
// shader memory than some phones have.
uniform vec4 lamp_a;  // xyz position, w brightness
uniform vec4 lamp_b;
uniform vec4 lamp_c;

uniform float bumpers = 0.0;  // 1 on painted panels: cuts grilles, ducts and panel gaps

varying vec3 at;
varying vec3 body;  // position on the car: x left, y up, z forward, in metres
varying vec3 body_normal;

float hash(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	body = VERTEX;
	body_normal = NORMAL;
}

// Signed distance to a four-sided shape, negative inside.
float shape(vec2 p, vec2 a, vec2 b, vec2 c, vec2 d) {
	vec2 v[4] = {a, b, c, d};
	float best = dot(p - a, p - a);
	float way = 1.0;
	for (int i = 0, j = 3; i < 4; j = i, i++) {
		vec2 e = v[j] - v[i];
		vec2 w = p - v[i];
		vec2 q = w - e * clamp(dot(w, e) / dot(e, e), 0.0, 1.0);
		best = min(best, dot(q, q));
		bvec3 cond = bvec3(p.y >= v[i].y, p.y < v[j].y, e.x * w.y > e.y * w.x);
		if (all(cond) || all(not(cond))) {
			way = -way;
		}
	}
	return way * sqrt(best);
}

// The same openings as FRONT_GRILLE and so on in tools/build_models.py. p.x is distance from the middle.
float opening(vec2 p, bool front) {
	if (front) {
		return min(shape(p, vec2(-0.47, 0.185), vec2(0.47, 0.185), vec2(0.37, 0.385), vec2(-0.37, 0.385)),
				shape(p, vec2(0.68, 0.30), vec2(0.97, 0.25), vec2(1.00, 0.44), vec2(0.74, 0.42)));
	}
	return min(shape(p, vec2(-0.60, 0.64), vec2(0.60, 0.64), vec2(0.72, 0.80), vec2(-0.72, 0.80)),
			shape(p, vec2(0.76, 0.46), vec2(0.96, 0.49), vec2(0.98, 0.66), vec2(0.83, 0.62)));
}

float line(vec2 p, vec2 a, vec2 b) {
	vec2 w = p - a;
	vec2 e = b - a;
	return length(w - e * clamp(dot(w, e) / dot(e, e), 0.0, 1.0));
}

// Distance from the nearest wall of a honeycomb, 0 on the wall.
float honeycomb(vec2 p) {
	const vec2 r = vec2(1.0, 1.7320508);
	vec2 a = mod(p, r) - r * 0.5;
	vec2 b = mod(p - r * 0.5, r) - r * 0.5;
	vec2 g = abs(dot(a, a) < dot(b, b) ? a : b);
	return 0.5 - max(dot(g, r * 0.5), g.x);
}

// Soft rectangle of light where a mirrored ray passes a street lamp.
float lamp(vec3 ray, vec4 l) {
	if (ray.y < 0.03) {
		return 0.0;
	}
	vec2 miss = at.xz + ray.xz * ((l.y - at.y) / ray.y) - l.xz;
	return l.w * exp(-dot(miss, miss) * 0.55);
}

void fragment() {
	vec3 world_normal = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 world_view = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 ray = reflect(-world_view, world_normal);
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fresnel = 0.05 + 0.95 * pow(1.0 - facing, 5.0);

	// Flakes: tiny random tilts that glitter close up and fade with distance.
	vec3 cell = floor(at * 420.0);
	float near = clamp(1.0 - length(VERTEX) / 7.0, 0.0, 1.0);
	float flake = pow(hash(cell), 14.0) * near * pow(facing, 2.0);

	// Metallic paint darkens and deepens towards the edges.
	ALBEDO = paint * mix(0.35, 1.0, pow(facing, 0.8)) + paint * flake * 0.8;
	METALLIC = 0.55;
	ROUGHNESS = 0.13;
	SPECULAR = 0.7;

	vec3 mirrored = vec3(1.0, 0.72, 0.4) * (lamp(ray, lamp_a) + lamp(ray, lamp_b) + lamp(ray, lamp_c)) * 2.2;
	// Buildings stand roughly 22 m away; anything lower or higher is road or sky.
	vec3 wall = at + ray * (22.0 / max(length(ray.xz), 0.15));
	if (wall.y > 0.5 && wall.y < 45.0) {
		vec3 id = floor(vec3(wall.x / 3.2, wall.y / 3.4, wall.z / 3.2));
		vec3 f = fract(vec3(wall.x / 3.2, wall.y / 3.4, wall.z / 3.2));
		float pick = hash(id + 7.0);
		float pane = smoothstep(0.1, 0.3, f.y) * smoothstep(0.95, 0.75, f.y);
		float blur = clamp(1.0 - fwidth(wall.y) * 0.25, 0.0, 1.0);
		mirrored += mix(vec3(1.0, 0.75, 0.42), vec3(0.55, 0.8, 1.0), step(0.9, pick))
				* mix(0.10, step(0.72, pick) * pane, blur) * (wall.y < 4.0 ? 1.3 : 0.7);
	}
	EMISSION = mirrored * (fresnel + 0.10) * street * (1.0 - 0.85 * daylight);
	// By day the house fronts hide the lower sky, which gives the paint its dark and light bands.
	if (daylight > 0.5 && street > 0.5) {
		float roof = 14.0 + 16.0 * hash(floor(vec3(wall.x / 26.0, 3.0, wall.z / 26.0)));
		float hidden = 1.0 - smoothstep(roof, roof + 2.0 + fwidth(wall.y), wall.y);
		float storey = 0.75 + 0.25 * smoothstep(0.2, 0.4, abs(fract(wall.y / 3.6) - 0.5));
		vec3 front_color = ray.y > 0.0 ? vec3(0.20, 0.19, 0.18) * storey : vec3(0.10, 0.10, 0.105);
		RADIANCE = vec4(front_color, hidden * 0.92);
	}

	bool front = body.z > 0.0;
	vec2 p = vec2(abs(body.x), body.y);
	float pixel = max(length(fwidth(body.xy)), 0.0005);
	float facing_out = body_normal.z * sign(body.z);
	if (bumpers > 0.5 && abs(body.z) > 1.3 && facing_out > 0.12) {
		// Panel gaps.
		float gap = front
				? min(line(p, vec2(0.0, 0.535), vec2(0.42, 0.55)), min(line(p, vec2(0.42, 0.55), vec2(0.52, 0.635)), line(p, vec2(0.80, 0.63), vec2(1.12, 0.56))))
				: min(line(p, vec2(0.0, 0.605), vec2(0.70, 0.605)), min(line(p, vec2(0.70, 0.605), vec2(0.80, 0.72)), line(p, vec2(0.80, 0.72), vec2(1.12, 0.70))));
		float seam = (1.0 - smoothstep(0.0018, 0.0018 + pixel, gap)) * clamp(0.004 / pixel, 0.0, 1.0);
		ALBEDO *= 1.0 - 0.95 * seam;
		EMISSION *= 1.0 - seam;

		float edge = opening(p, front);
		float inside = 1.0 - smoothstep(-pixel, 0.0, edge);
		if (inside > 0.0) {
			// Follow the view through the hole: first its side wall or the mesh, then darkness.
			vec3 look = transpose(mat3(MODEL_MATRIX)) * -world_view;
			vec2 slide = look.xy / max(-look.z * sign(body.z), 0.2);
			slide.x *= sign(body.x);
			vec2 deep = p + slide * 0.035;
			float wall = smoothstep(-0.002, 0.002, opening(deep, front));
			float comb = honeycomb(deep / 0.030);
			float soft = pixel / 0.030;
			float strand = mix(1.0 - smoothstep(0.07, 0.10 + soft, comb), 0.3, clamp(soft * 1.5, 0.0, 1.0));
			float glint = clamp(0.4 - slide.y, 0.0, 1.0);
			vec3 hole = mix(vec3(0.001), vec3(0.045, 0.046, 0.05) * (0.6 + glint), strand);
			hole = mix(hole, vec3(0.022), wall);
			ALBEDO = mix(ALBEDO, hole, inside);
			METALLIC = mix(METALLIC, 0.0, inside);
			ROUGHNESS = mix(ROUGHNESS, mix(1.0, 0.45, strand), inside);
			SPECULAR = mix(SPECULAR, 0.4 * strand, inside);
			EMISSION *= 1.0 - inside;
		}
	}
}
