shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

// Keyframed by the attack animation so the stroke and sparks can be scrubbed together.
instance uniform float progress : hint_range(0.0, 1.0) = 0.0;

group_uniforms palette;
uniform vec4 ink_color : source_color = vec4(0.08, 0.18, 0.32, 1.0);
uniform vec4 shadow_color : source_color = vec4(0.15, 0.43, 0.68, 1.0);
uniform vec4 blade_color : source_color = vec4(0.38, 0.76, 0.89, 1.0);
uniform vec4 highlight_color : source_color = vec4(0.89, 0.99, 1.0, 1.0);
uniform float opacity : hint_range(0.0, 1.0) = 0.96;

group_uniforms stroke;
uniform float radius_x : hint_range(12.0, 150.0, 1.0) = 92.0;
uniform float radius_y : hint_range(12.0, 150.0, 1.0) = 59.0;
// Pulls the upper tip toward the wielder without moving the lower edge.
uniform float upper_arc_lean : hint_range(0.0, 60.0, 1.0) = 0.0;
uniform float start_angle : hint_range(-180.0, 180.0, 1.0) = -40.0;
uniform float sweep_angle : hint_range(25.0, 250.0, 1.0) = 166.0;
uniform float thickness : hint_range(2.0, 50.0, 0.5) = 23.0;
uniform float taper : hint_range(0.25, 3.0) = 0.75;
uniform float line_width : hint_range(0.0, 5.0) = 1.25;
uniform float highlight_width : hint_range(0.0, 12.0) = 3.5;
uniform float brush_variation : hint_range(0.0, 5.0) = 1.5;

group_uniforms motion;
uniform float follow_through : hint_range(-90.0, 90.0, 1.0) = 23.0;
uniform float expansion : hint_range(0.0, 28.0, 0.5) = 10.0;
uniform float stroke_fade_start : hint_range(0.05, 0.8) = 0.30;
uniform float stroke_fade_end : hint_range(0.1, 1.0) = 0.79;

group_uniforms trails;
uniform float trail_opacity : hint_range(0.0, 1.0) = 0.64;
uniform float trail_spacing : hint_range(0.0, 24.0, 0.5) = 9.0;
uniform float trail_width : hint_range(0.5, 10.0, 0.5) = 3.5;

group_uniforms particles;
uniform int particle_count : hint_range(0, 24, 1) = 11;
uniform vec4 particle_color : source_color = vec4(0.48, 0.84, 1.0, 1.0);
uniform float particle_size : hint_range(0.0, 8.0, 0.1) = 2.7;
uniform float particle_drift : hint_range(0.0, 48.0, 1.0) = 27.0;
uniform float particle_spread : hint_range(0.0, 1.0) = 0.86;
uniform float particle_opacity : hint_range(0.0, 1.0) = 0.9;

varying vec2 local_position;
varying vec4 modulation;

void vertex() {
	// The scene draws a quad from (-260, -260) to (260, 260).
	float trail_margin = expansion + trail_spacing * 1.7 + trail_width + brush_variation;
	float spark_margin = particle_drift * 1.13 + particle_size * 2.4 + 12.0;
	float margin = max(trail_margin, spark_margin) + 4.0;
	float lean_margin = upper_arc_lean * (1.0 + margin / radius_y);
	VERTEX *= (vec2(radius_x + lean_margin, radius_y) + margin) / 260.0;
	local_position = VERTEX;
	modulation = COLOR;
}

float coverage(float distance_to_edge, float antialias) {
	return 1.0 - smoothstep(-antialias, antialias, distance_to_edge);
}

vec4 paint(vec4 color, float amount) {
	float alpha = color.a * amount;
	return vec4(color.rgb * alpha, alpha);
}

vec4 over(vec4 upper, vec4 lower) {
	return upper + lower * (1.0 - upper.a);
}

float trail(float angle_fraction, float edge, float start, float end, float offset, float antialias) {
	float position = clamp((angle_fraction - start) / (end - start), 0.0, 1.0);
	float profile = sin(PI * position);
	float width = trail_width * profile;
	float center = offset + trail_spacing * 0.36 * position;
	float tip_distance = max(start - angle_fraction, angle_fraction - end) * 180.0;
	return coverage(max(abs(edge - center) - width, tip_distance), antialias) * sqrt(max(profile, 0.0));
}

float hash(float value) {
	return fract(sin(value * 17.415) * 43758.5453);
}

float upper_arc_offset(float y) {
	float height = max(-y / radius_y, 0.0);
	return -upper_arc_lean * height * smoothstep(0.0, 0.28, height);
}

void fragment() {
	float antialias = max(length(fwidth(local_position)) * 0.57, 0.015);
	if (progress <= 0.0 || progress >= 1.0) {
		discard;
	}

	vec2 radii = vec2(radius_x, radius_y);
	float phase = progress * (2.0 - progress);
	float start = radians(start_angle);
	float sweep = radians(sweep_angle);
	vec2 arc_position = local_position - vec2(upper_arc_offset(local_position.y), 0.0);
	vec2 ellipse = arc_position / radii;
	float ellipse_length = length(ellipse);
	float radial_scale = max(length(arc_position) / max(ellipse_length, 0.00001), min(radius_x, radius_y));
	float angle = atan(ellipse.y, ellipse.x);
	float angle_fraction = mod(angle - start - radians(follow_through) * phase + TAU, TAU) / sweep;
	float arc_end = mix(0.63, 1.0, smoothstep(0.0, 0.23, progress));
	float arc_start = 0.17 * smoothstep(0.30, 0.9, progress);
	float along_stroke = clamp((angle_fraction - arc_start) / (arc_end - arc_start), 0.0, 1.0);
	float stroke_profile = pow(max(sin(PI * along_stroke), 0.0), taper) * mix(1.0, 0.6, along_stroke);
	float width = thickness * stroke_profile * mix(1.0, 0.42, phase);
	float brush = brush_variation * (0.63 * sin(angle * 7.0) + 0.37 * sin(angle * 16.0));
	float edge = (ellipse_length - 1.0) * radial_scale - expansion * phase - brush;
	float tip_distance = max(arc_start - angle_fraction, angle_fraction - arc_end) * radial_scale * sweep;
	float silhouette = max(max(edge, -edge - width), tip_distance);
	float fill_mask = coverage(silhouette, antialias) * smoothstep(0.0, 1.4, width);
	float taper_fade = smoothstep(0.01, 0.14, progress);
	float stroke_end = max(stroke_fade_start + 0.01, stroke_fade_end);
	float stroke_alpha = taper_fade * (1.0 - smoothstep(stroke_fade_start, stroke_end, progress));

	float color_break = -0.57 * width + 1.15 * sin(angle_fraction * 15.0);
	vec4 fill = mix(shadow_color, blade_color, smoothstep(color_break - antialias, color_break + antialias, edge));
	float highlight_edge = -line_width - highlight_width * mix(1.0, 0.57, along_stroke);
	float highlight = smoothstep(highlight_edge - antialias, highlight_edge + antialias, edge);
	fill = mix(fill, highlight_color, highlight * smoothstep(0.0, 1.0, highlight_width));
	float line = smoothstep(line_width - antialias, line_width + antialias, -silhouette);
	fill = mix(fill, ink_color, (1.0 - line) * smoothstep(0.0, 1.0, line_width));

	float wisps = trail(angle_fraction, edge, 0.12, 0.62, trail_spacing, antialias);
	wisps += trail(angle_fraction, edge, 0.45, 0.94, -trail_spacing - width * 0.95, antialias) * 0.72;
	float trail_alpha = smoothstep(0.04, 0.24, progress) * (1.0 - smoothstep(0.52, 0.98, progress));
	vec4 result = paint(blade_color, min(wisps, 1.0) * trail_alpha * trail_opacity);
	result = over(paint(fill, fill_mask * stroke_alpha), result);

	if (particle_size > 0.0 && particle_opacity > 0.0) {
		for (int index = 0; index < particle_count; index++) {
			float seed = float(index) + 1.0;
			float offset = hash(seed + 14.0);
			float birth = mix(0.04, 0.36, offset);
			float life = clamp((progress - birth) / (1.0 - birth), 0.0, 1.0);
			float size = particle_size * mix(0.48, 1.55, hash(seed + 37.0)) * mix(1.0, 0.18, life);
			float along_arc = (float(index) + mix(0.18, 0.82, offset)) / float(particle_count);
			float bearing = start + sweep * mix(0.47, along_arc, particle_spread) + radians(follow_through) * birth;
			vec2 radial = vec2(cos(bearing), sin(bearing));
			vec2 tangent = vec2(-radial.y, radial.x);
			float drift = particle_drift * life * (2.0 - life);
			vec2 center = radial * (radii + mix(-8.0, 12.0, hash(seed + 6.0)) + drift);
			center += tangent * drift * mix(0.06, 0.51, hash(seed + 26.0));
			center.x += upper_arc_offset(center.y);
			vec2 relative = local_position - center;
			float diamond = abs(dot(relative, radial)) + abs(dot(relative, tangent)) * mix(0.43, 1.0, offset) - size;
			float sparkle = coverage(diamond, antialias);
			float alpha = smoothstep(0.0, 0.12, life) * (1.0 - smoothstep(0.44, 1.0, life));
			vec4 spark = mix(particle_color, highlight_color, 0.6 * hash(seed + 5.0));
			result = over(paint(spark, sparkle * alpha * particle_opacity), result);
		}
	}

	COLOR = result * vec4(modulation.rgb, 1.0) * (opacity * modulation.a);
}
