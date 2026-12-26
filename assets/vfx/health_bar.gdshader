shader_type spatial;
// Camera-facing health bar: red = health left, pale = just lost, dark = empty.
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

uniform float fill : hint_range(0.0, 1.0) = 1.0;
uniform float trail : hint_range(0.0, 1.0) = 1.0;
uniform vec4 fill_color : source_color = vec4(0.6, 0.07, 0.05, 1.0);
uniform vec4 trail_color : source_color = vec4(0.85, 0.7, 0.45, 1.0);
uniform vec4 empty_color : source_color = vec4(0.06, 0.05, 0.045, 1.0);

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec3 color = empty_color.rgb;
	// Thin dark border (the bar is 10 times wider than it is tall).
	vec2 inner = (UV - vec2(0.012, 0.12)) / vec2(0.976, 0.76);
	if (inner.x > 0.0 && inner.x < 1.0 && inner.y > 0.0 && inner.y < 1.0) {
		if (inner.x < fill) {
			color = fill_color.rgb;
		} else if (inner.x < trail) {
			color = trail_color.rgb;
		}
	}
	ALBEDO = color;
}
