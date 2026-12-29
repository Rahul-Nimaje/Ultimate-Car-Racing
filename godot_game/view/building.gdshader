shader_type spatial;
// A photographed facade above a row of shops you can see into.
// INSTANCE_CUSTOM: size in metres (xyz) and a random seed (w).

uniform sampler2D color_map : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D glow_map : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_map : hint_normal, repeat_enable, filter_linear_mipmap;
uniform sampler2D rough_map : repeat_enable, filter_linear_mipmap;
uniform sampler2D interiors : source_color, repeat_enable, filter_linear_mipmap;  // panoramas, stacked

uniform vec2 bay = vec2(3.0, 3.4);  // one window with its share of wall, in metres
uniform vec2 bays = vec2(12.0);  // windows per texture repeat
uniform vec2 shift = vec2(0.0);  // where a bay starts, as a share of a bay
uniform bool lights_from_map = true;  // otherwise windows are picked at random and lit
uniform float glow = 1.6;
uniform float shop_height = 4.4;
uniform float shop_floors = 1.0;  // more than one makes a shopping mall
uniform float shop_width = 7.5;
uniform bool carved = false;  // a stone front with pilasters and cornices, drawn here instead of photographed
uniform float daylight = 0.0;
uniform float lamplight = 1.0;
uniform float indoor = 1.0;

const float ROOMS = 6.0;

varying vec3 at;
varying flat vec3 size;
varying flat float seed;
varying flat vec3 right;
varying flat vec3 outward;
varying vec2 wall;  // metres along the wall and above the pavement

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1030));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}

void vertex() {
	size = INSTANCE_CUSTOM.xyz;
	seed = INSTANCE_CUSTOM.w;
	vec3 side = abs(NORMAL.y) > 0.5 ? vec3(1.0, 0.0, 0.0) : cross(vec3(0.0, 1.0, 0.0), NORMAL);
	vec3 metres = VERTEX * size;
	wall = vec2(dot(metres, side) + dot(size, abs(side)) * 0.5, metres.y + size.y * 0.5);
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	right = normalize((MODEL_MATRIX * vec4(side / size, 0.0)).xyz);
	outward = normalize((MODEL_MATRIX * vec4(NORMAL / size, 0.0)).xyz);
	TANGENT = side;
	BINORMAL = vec3(0.0, 1.0, 0.0);
}

// Traces the view into a box-shaped room and reads the panorama where the ray lands.
vec3 room(vec2 p, vec3 ray, float pick, float detail) {
	vec3 box = vec3(shop_width, shop_height, 9.0);
	vec3 from = vec3(p, 0.0);
	vec3 reach = (step(vec3(0.0), ray) * box - from) / (ray + sign(ray) * 1e-4 + 1e-5);
	vec3 hit = from + ray * min(min(reach.x, reach.y), reach.z);
	vec3 look = normalize(hit - vec3(box.x * 0.5, 1.7, box.z * 0.45));
	float index = floor(pick * ROOMS);
	vec2 uv = vec2(atan(look.x, look.z) / TAU + 0.5 + pick * 7.0, acos(clamp(look.y, -1.0, 1.0)) / PI);
	uv.y = (index + clamp(uv.y, 0.02, 0.98)) / ROOMS;
	vec3 seen = textureLod(interiors, uv, detail).rgb;
	return seen * mix(1.0, 0.55, hit.z / box.z);
}

void fragment() {
	vec3 lamp_tint = vec3(1.0, 0.62, 0.28);
	if (abs(outward.y) > 0.5) {
		ALBEDO = vec3(mix(0.05, 0.16, daylight));
		ROUGHNESS = 0.9;
	} else if (wall.y < shop_height * shop_floors) {
		float level = floor(wall.y / shop_height);
		vec2 cell = vec2(floor(wall.x / shop_width), level);
		vec2 p = vec2(mod(wall.x, shop_width), mod(wall.y, shop_height));
		float pick = hash(cell + seed * 61.0);
		vec3 view = normalize(at - CAMERA_POSITION_WORLD);
		vec3 ray = vec3(dot(view, right), view.y, max(dot(view, -outward), 0.02));

		// Pillars between shops, a low wall, a sign band above, thin bars between panes.
		vec2 blur = fwidth(wall) + 0.001;
		float edge = min(p.x, shop_width - p.x);
		float pane = smoothstep(0.28, 0.28 + blur.x, edge)
				* smoothstep(0.35, 0.35 + blur.y, p.y) * (1.0 - smoothstep(shop_height - 0.95, shop_height - 0.95 + blur.y, p.y));
		float bar_at = abs(mod(p.x, shop_width / 4.0) - shop_width / 8.0);
		pane *= smoothstep(0.035, 0.035 + blur.x, abs(bar_at - shop_width / 8.0));

		float shut = step(0.88, hash(cell * 3.0 + seed * 17.0)) * step(shop_floors, 1.5);
		float slats = 0.6 + 0.4 * smoothstep(0.1, 0.4, abs(fract(p.y * 7.0) - 0.5));
		vec3 inside = room(p, ray, pick, clamp(log2(length(VERTEX) / 22.0), 0.0, 4.0));
		float mirror = 0.04 + 0.96 * pow(1.0 - clamp(dot(view, -outward), 0.0, 1.0), 5.0);

		vec3 stone = (carved ? texture(color_map, wall * 0.25).rgb * vec3(0.34, 0.33, 0.31) : texture(color_map, wall * 0.03).rgb * 0.15 + 0.035) * (1.0 + daylight * 0.7);
		ALBEDO = mix(stone, mix(vec3(0.01), vec3(0.16) * slats, shut), pane);
		ROUGHNESS = mix(0.7, mix(0.06, 0.5, shut), pane);
		EMISSION = inside * indoor * pane * (1.0 - shut) * (1.0 - mirror) * 1.15 + stone * lamp_tint * lamplight * 0.5 * (1.0 - pane);
		// The canopy keeps the sky off the shop fronts.
		AO = mix(1.0, 0.45, daylight * smoothstep(0.0, shop_height, p.y));
		AO_LIGHT_AFFECT = 0.4;
	} else if (carved) {
		vec2 count = vec2(wall.x / bay.x, (wall.y - shop_height * shop_floors) / bay.y);
		vec2 id = floor(count);
		vec2 p = fract(count) * bay;
		vec2 soft = fwidth(wall) * 0.75 + 0.002;
		float side = min(p.x, bay.x - p.x);
		// From the outside in: pilaster, wall, moulded frame, glass with a cross bar.
		float pilaster = 1.0 - smoothstep(0.34, 0.34 + soft.x, side);
		float flutes = pilaster * (0.5 + 0.5 * cos(side * 55.0)) * clamp(0.03 / soft.x - 0.4, 0.0, 1.0);
		vec2 from_frame = vec2(side - 0.62, min(p.y - 0.75, bay.y - 0.62 - p.y));
		float frame = smoothstep(-soft.x, 0.0, from_frame.x) * smoothstep(-soft.y, 0.0, from_frame.y);
		float pane = smoothstep(0.13, 0.13 + soft.x, from_frame.x) * smoothstep(0.13, 0.13 + soft.y, from_frame.y);
		pane *= smoothstep(0.035, 0.035 + soft.x, abs(p.x - bay.x * 0.5)) * smoothstep(0.03, 0.03 + soft.y, abs(p.y - bay.y * 0.60));
		float cornice = smoothstep(bay.y - 0.34, bay.y - 0.34 + soft.y, p.y);
		float every = step(2.5, mod(id.y, 4.0));  // a deep one above every fourth floor
		float under = (1.0 - smoothstep(0.0, 0.30 + 0.35 * every, bay.y - 0.34 - p.y)) * (1.0 - cornice);
		float teeth = every * cornice * step(0.5, fract(wall.x * 2.6)) * step(p.y, bay.y - 0.17);
		float sill = smoothstep(0.55, 0.55 + soft.y, p.y) * (1.0 - smoothstep(0.75, 0.75 + soft.y, p.y)) * smoothstep(0.5, 0.52, side);
		vec3 stone = texture(color_map, wall * 0.25).rgb * vec3(0.80, 0.77, 0.72) * (0.78 + 0.22 * texture(color_map, wall * 0.021).g);
		stone *= mix(vec3(1.0), mix(vec3(0.72, 0.60, 0.50), vec3(0.80, 0.84, 0.88), step(0.5, seed)), step(0.35, fract(seed * 7.0)));
		stone *= 1.0 - 0.50 * under - 0.35 * teeth - 0.28 * flutes;
		stone *= 1.0 - 0.45 * (1.0 - smoothstep(0.0, 0.5, side - 0.34)) * (1.0 - pilaster);
		stone *= 1.0 + 0.18 * sill + 0.15 * cornice;
		stone = mix(stone, vec3(0.045, 0.047, 0.05), frame);
		float pick = hash(id + seed * 83.0);
		float shade = smoothstep(0.0, 0.5, bay.y - 0.75 - p.y);  // the reveal shades the top of the glass
		float curtain = step(0.45, fract(pick * 31.0)) * step(0.32 + 0.3 * fract(pick * 13.0), abs(p.x / bay.x - 0.5) * 2.6);
		vec3 tint = mix(vec3(1.0, 0.70, 0.36), vec3(0.95, 0.90, 0.80), step(0.75, fract(pick * 7.0)));
		float on = step(mix(0.52, 0.60, daylight), pick);
		ALBEDO = mix(stone, vec3(0.012, 0.014, 0.018), pane);
		ROUGHNESS = mix(0.85, 0.05, pane);
		EMISSION = tint * pane * on * (0.35 + 0.65 * fract(p.y / bay.y + 0.1)) * (1.0 - 0.55 * curtain) * (0.35 + 0.65 * fract(pick * 53.0)) * glow * indoor;
		AO = mix(1.0, 0.4 + 0.6 * shade, pane);
		EMISSION += stone * (1.0 - pane) * lamp_tint * 0.35 * lamplight * exp(-(wall.y - 4.0) / 7.0);
	} else {
		vec2 count = vec2(wall.x / bay.x, (wall.y - shop_height * shop_floors) / bay.y);
		vec2 jump = floor(vec2(hash(vec2(seed, 3.0)), hash(vec2(seed, 5.0))) * bays);
		vec2 uv = (count + shift + jump) / bays;
		uv.y = -uv.y;
		vec3 base = texture(color_map, uv).rgb;
		float rough = texture(rough_map, uv).g;
		ALBEDO = base * mix(lights_from_map ? 0.35 : 0.8, 1.0, daylight);
		ROUGHNESS = rough;
		NORMAL_MAP = texture(normal_map, uv).rgb;
		if (lights_from_map) {
			EMISSION = texture(glow_map, uv).rgb * glow * indoor * mix(1.0, 0.6, daylight);
		} else {
			vec2 id = floor(count + 0.001);
			vec2 f = fract(count);
			float pick = hash(id + seed * 83.0);
			float glass = 1.0 - smoothstep(0.25, 0.45, rough);
			// Lamp-lit rooms: brighter by the ceiling, curtains drawn part way in some.
			float curtain = step(0.5, fract(pick * 31.0)) * step(f.x, 0.3 + 0.25 * fract(pick * 13.0));
			vec3 tint = mix(vec3(1.0, 0.68, 0.36), vec3(0.85, 0.92, 1.0), step(0.8, fract(pick * 7.0)));
			EMISSION = tint * glass * step(0.66, pick) * (0.25 + 0.75 * f.y) * (1.0 - 0.6 * curtain)
					* (0.3 + 0.7 * fract(pick * 53.0)) * (base * 1.5 + 0.35) * glow * indoor;
		}
		// Street light washing up the wall.
		EMISSION += base * lamp_tint * lamplight * 0.35 * exp(-(wall.y - 4.0) / 7.0);
	}
	SPECULAR = 0.5;
}
