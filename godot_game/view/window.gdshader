shader_type spatial;
// House window: a furnished room behind curtains when lit, dark glass otherwise. UV covers one window.

uniform sampler2D interiors : source_color, repeat_enable, filter_linear_mipmap;
uniform float lit = 1.0;
uniform float indoor = 1.0;

varying flat float pick;
varying vec3 at;
varying flat vec3 right;
varying flat vec3 outward;

void vertex() {
	vec3 home = MODEL_MATRIX[3].xyz;
	outward = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	right = cross(vec3(0.0, 1.0, 0.0), outward);
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	pick = fract(sin(dot(floor(home + NORMAL * 5.0), vec3(12.99, 78.23, 37.72))) * 43758.5);
}

void fragment() {
	vec3 view = normalize(at - CAMERA_POSITION_WORLD);
	vec3 ray = vec3(dot(view, right), view.y, max(dot(view, -outward), 0.15));
	vec3 look = normalize(vec3((UV.x - 0.5) * 0.9, (0.5 - UV.y) * 0.7 - 0.05, 0.6) + ray * 0.5);
	float index = floor(pick * 2.0);  // the two that look like living rooms
	vec2 uv = vec2(atan(look.x, look.z) / TAU + pick * 5.0, acos(look.y) / PI);
	vec3 room = textureLod(interiors, vec2(uv.x, (index + clamp(uv.y, 0.02, 0.98)) / 6.0), clamp(log2(length(VERTEX) / 14.0), 0.0, 4.0)).rgb;
	float side = abs(UV.x - 0.5) * 2.0;
	float drawn = mix(0.95, 0.45, fract(pick * 7.0));
	float curtain = smoothstep(drawn - 0.02, drawn + 0.02, side);
	float folds = 0.75 + 0.25 * sin(UV.x * 90.0);
	vec3 shine = mix(room * vec3(1.0, 0.82, 0.6) * 1.2, vec3(0.75, 0.46, 0.22) * folds, curtain);
	ALBEDO = vec3(0.012, 0.014, 0.02);
	ROUGHNESS = 0.06;
	SPECULAR = 0.6;
	EMISSION = shine * lit * indoor * (0.65 + 0.35 * (1.0 - UV.y));
}
