shader_type canvas_item;
// Speed: the edges of the picture streak away from the point the car heads for. The car stays sharp.

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform float amount = 0.0;
uniform vec2 ahead = vec2(0.5, 0.42);
uniform float inside = 0.0;

void fragment() {
	vec2 out_from = SCREEN_UV - ahead;
	float wide = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	float away = length(out_from * vec2(wide, 1.0));
	vec2 car = (SCREEN_UV - vec2(0.5, 0.70)) * vec2(wide, 1.0) / vec2(0.30, 0.27);
	float keep = mix(smoothstep(0.85, 1.5, length(car)), 1.0 - smoothstep(0.50, 0.60, SCREEN_UV.y), inside);
	float power = amount * smoothstep(0.10, 0.75, away) * keep;
	vec3 sum = vec3(0.0);
	float jitter = fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453);
	for (int i = 0; i < 8; i++) {
		sum += texture(screen, SCREEN_UV - out_from * power * ((float(i) + jitter) / 8.0)).rgb;
	}
	sum /= 8.0;
	sum *= 1.0 - 0.28 * smoothstep(0.55, 1.15, away);
	COLOR = vec4(sum, 1.0);
}
