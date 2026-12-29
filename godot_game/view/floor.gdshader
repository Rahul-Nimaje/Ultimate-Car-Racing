shader_type spatial;
// Showroom floor: a dark polished disc that melts into the background, so no horizon shows.

uniform vec3 backdrop : source_color = vec3(0.043, 0.051, 0.125);

varying vec2 at;

void vertex() {
	at = VERTEX.xz;
}

void fragment() {
	float away = smoothstep(3.0, 10.0, length(at));
	ALBEDO = mix(vec3(0.02, 0.022, 0.05), vec3(0.0), away);
	EMISSION = backdrop * away;
	ROUGHNESS = 0.42;
	SPECULAR = 0.4 * (1.0 - away);
	ALPHA = mix(0.84, 1.0, away);
}
