shader_type spatial;
render_mode unshaded, cull_front, fog_disabled, shadows_disabled;
// The sky dome: a photograph by day, stars over the glow of the city by night.

uniform sampler2D photo : source_color, repeat_enable, filter_linear;
uniform float daylight = 0.0;
uniform float turn = 0.0;

varying vec3 dir;

float hash(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

void vertex() {
	dir = normalize(VERTEX);
}

void fragment() {
	vec3 d = normalize(dir);
	if (daylight > 0.5) {
		// The picture reaches a little below the horizon.
		float down = acos(clamp(d.y, -1.0, 1.0)) / PI;
		vec3 seen = textureLod(photo, vec2(atan(d.x, -d.z) / TAU + 0.5 + turn, min(down * 2048.0 / 1100.0, 0.955)), 0.0).rgb;
		ALBEDO = mix(vec3(0.60, 0.65, 0.71), seen * 1.05, smoothstep(-0.01, 0.16, d.y));
	} else {
		float up = max(d.y, 0.0);
		vec3 color = mix(vec3(0.15, 0.10, 0.17), vec3(0.05, 0.055, 0.12), smoothstep(0.0, 0.25, up));
		ALBEDO = mix(color, vec3(0.018, 0.022, 0.05), smoothstep(0.15, 0.7, up));
	}
}
