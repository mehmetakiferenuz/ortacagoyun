shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
// Burnt ground. Vertex red = how hot it still is, vertex alpha = how dark.
// UV = world position in metres.

uniform vec3 soot_color : source_color = vec3(0.045, 0.035, 0.03);
uniform vec3 glow_color : source_color = vec3(1.0, 0.36, 0.06);
uniform float darkness = 0.75;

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
	float patches = noise(UV * 2.1 + 40.0) * 0.65 + noise(UV * 6.7 + 9.0) * 0.35;
	float soot = smoothstep(0.18, 0.62, patches * 0.7 + COLOR.a * 0.75 - 0.45);
	float embers = smoothstep(0.6, 0.85, noise(UV * 5.3 + 70.0) * 0.6 + COLOR.r * 0.5) * COLOR.r;
	ALBEDO = mix(soot_color, glow_color, embers);
	ALPHA = soot * mix(darkness, 1.0, embers);
}
