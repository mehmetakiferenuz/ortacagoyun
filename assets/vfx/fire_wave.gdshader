shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// Curtain of fire. UV.x = metres along the curtain, UV.y = 0 at the ground, 1 at the tips.
// Vertex alpha thins the flames out towards the ends of the wave.

uniform vec3 core_color : source_color = vec3(1.0, 0.78, 0.36);
uniform vec3 mid_color : source_color = vec3(0.95, 0.34, 0.06);
uniform vec3 tip_color : source_color = vec3(0.42, 0.05, 0.01);
uniform float brightness = 1.15;
uniform float rise_speed = 2.6;
uniform float flames_per_metre = 1.7;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 p = vec2(UV.x * flames_per_metre, UV.y * 1.6 - TIME * rise_speed);
	float n = noise(p) * 0.6 + noise(p * 2.3 + 11.0) * 0.3 + noise(p * 5.1 + 3.0) * 0.1;
	// Tongues: the higher up, the more of the noise is cut away.
	float heat = n * 1.45 + 0.25 - UV.y * 1.15;
	heat *= COLOR.a;
	float body = smoothstep(0.18, 0.55, heat);
	vec3 color = mix(tip_color, mid_color, smoothstep(0.2, 0.55, heat));
	color = mix(color, core_color, smoothstep(0.6, 1.05, heat));
	ALBEDO = color * brightness;
	ALPHA = body * smoothstep(0.0, 0.06, UV.y);
}
