shader_type canvas_item;

uniform vec2 art_size = vec2(440.0, 300.0);
uniform float walk_surface_y = 28.0;
uniform vec4 atlas_region = vec4(0.0, 0.0, 1.0, 1.0);
uniform sampler2D platform_atlas : source_color, filter_linear, repeat_disable;
uniform int animation_mode = 0;
uniform bool crumble_under_load = false;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float breakup : hint_range(0.0, 1.0) = 0.0;

varying vec2 art_pixel;
varying vec4 tint;

const float TAU_VALUE = 6.2831853;

float countdown_pulse() {
	// Integrate the increasing pulse rate so it stays continuous as time runs out.
	float phase = progress * (0.85 + 2.5 * progress * progress);
	return (0.5 - 0.5 * cos(TAU_VALUE * phase)) * (1.0 - breakup);
}

void vertex() {
	art_pixel = VERTEX;
	tint = COLOR;
	if (breakup > 0.0) {
		// Leave room for the fragments below and to either side of the original quad.
		vec2 unit_position = art_pixel / art_size;
		vec2 padding = animation_mode == 1
			? vec2((unit_position.x * 2.0 - 1.0) * 64.0 * smoothstep(0.0, 0.45, breakup),
				unit_position.y * 200.0 * breakup)
			: (unit_position * 2.0 - 1.0) * vec2(18.0, 37.0) * breakup;
		art_pixel += padding;
		VERTEX += padding;
	}
	if (animation_mode == 1) {
		if (breakup == 0.0) {
			float seed = dot(MODEL_MATRIX[3].xy, vec2(0.004, 0.009));
			float phase = TIME * (crumble_under_load ? 43.0 : 26.0) + seed;
			float intensity = crumble_under_load ? mix(2.6, 3.9, progress) : 1.0;
			float depth = clamp((art_pixel.y - walk_surface_y) / 140.0, 0.0, 1.0);
			VERTEX.x += (3.8 * sin(phase) + 1.4 * sin(phase * 1.68 + 1.2)) * intensity;
			VERTEX.y += (1.15 * sin(phase * 0.83) + 1.1 * depth * sin(phase + 0.8)) * intensity;
			if (crumble_under_load) {
				VERTEX.y += 6.0 * (1.0 - smoothstep(0.0, 0.3, progress));
			}
		}
	} else {
		float idle_phase = TIME * 1.6 + dot(atlas_region.xy, vec2(8.2, 5.3));
		float float_weight = animation_mode == 0
			? (art_pixel.y - walk_surface_y) / (art_size.y - walk_surface_y) : 1.0;
		VERTEX.y += sin(idle_phase) * 1.4 * (1.0 - progress) * float_weight;
		if (animation_mode == 2) {
			VERTEX.x += sin(TIME * 20.0) * smoothstep(0.68, 1.0, progress) * (1.0 - breakup);
		}
	}
}

float grain(float x) {
	return fract(sin(x * 127.1) * 43758.5453);
}

float ridge(float y, float seed) {
	float step_index = floor(y * 0.094);
	float broad = mix(grain(step_index + seed), grain(step_index + seed + 1.0), fract(y * 0.094));
	return (broad - 0.5) * 13.0 + 1.2 * sin(y * 0.69 + seed);
}

vec2 seams(float y) {
	// Two offset, irregular fracture paths through the original brushwork.
	return art_size.x * vec2(0.37, 0.66) + vec2(
		0.19 * (y - 90.0) + ridge(y, 2.0),
		-0.12 * (y - 90.0) + ridge(y, 14.0)
	);
}

vec4 sample_art(vec2 pixel) {
	vec2 uv = clamp(pixel, vec2(0.5), art_size - vec2(0.5)) / art_size;
	vec4 ink = texture(platform_atlas, atlas_region.xy + uv * atlas_region.zw);
	vec2 inside = step(vec2(0.0), pixel) * (1.0 - step(art_size, pixel));
	ink.a *= inside.x * inside.y;
	return ink;
}

vec4 sample_piece(vec2 pixel, float piece, vec2 shift) {
	vec2 original = pixel - shift;
	vec2 fracture = seams(original.y);
	float left = smoothstep(-0.7, 0.7, original.x - fracture.x);
	float right = smoothstep(-0.7, 0.7, original.x - fracture.y);
	vec4 ink = sample_art(original);
	ink.a *= piece < 0.5 ? 1.0 - left : (piece < 1.5 ? left - right : right);
	return ink;
}

float fracture_ridge(float y, float seed) {
	float interval = y * 0.075 + seed;
	float segment = floor(interval);
	float offset = mix(grain(segment), grain(segment + 1.0), fract(interval));
	return (offset - 0.5) * 25.0 + (grain(floor(y * 0.41 + seed)) - 0.5) * 1.5;
}

vec2 crumble_seams(float y) {
	float depth = y - walk_surface_y;
	return art_size.x * vec2(0.34, 0.67) + vec2(
		0.23 * depth - 0.47 * max(depth - 58.0, 0.0) + fracture_ridge(y, 7.4),
		-0.17 * depth + 0.43 * max(depth - 92.0, 0.0) + fracture_ridge(y, 19.0)
	);
}

vec4 sample_crumble_piece(vec2 pixel, float piece, vec2 shift, float angle) {
	vec2 pivot = vec2(art_size.x * (0.19 + 0.31 * piece), walk_surface_y + 58.0);
	vec2 offset = pixel - shift - pivot;
	float c = cos(angle);
	float s = sin(angle);
	vec2 original = pivot + vec2(c * offset.x + s * offset.y, c * offset.y - s * offset.x);
	vec2 distance_to_seams = original.x - crumble_seams(original.y);
	vec2 section = smoothstep(vec2(-0.85), vec2(0.85), distance_to_seams);
	vec4 ink = sample_art(original);
	ink.a *= piece < 0.5 ? 1.0 - section.x : (piece < 1.5 ? section.x - section.y : section.y);
	float edge = piece < 0.5 ? abs(distance_to_seams.x) : (piece < 1.5
		? min(abs(distance_to_seams.x), abs(distance_to_seams.y)) : abs(distance_to_seams.y));
	ink.rgb *= mix(0.32, 1.0, smoothstep(0.0, 8.0, edge));
	return ink;
}

vec4 composite_pieces(vec4 left, vec4 middle, vec4 right, float fade) {
	float alpha = left.a + middle.a + right.a;
	vec3 color = (left.rgb * left.a + middle.rgb * middle.a + right.rgb * right.a) / max(alpha, 0.001);
	return vec4(color, min(alpha, 1.0) * fade);
}

vec4 crumble_art() {
	if (breakup > 0.0) {
		float opening = smoothstep(0.0, 0.36, breakup);
		float first_drop = breakup;
		float second_drop = max((breakup - 0.065) / 0.935, 0.0);
		float last_drop = max((breakup - 0.16) / 0.84, 0.0);
		vec4 left = sample_crumble_piece(art_pixel, 0.0,
			vec2(-22.0 * opening, 25.0 * second_drop + 112.0 * second_drop * second_drop), 0.16 * opening);
		vec4 middle = sample_crumble_piece(art_pixel, 1.0,
			vec2(-2.0 * opening, 18.0 * last_drop + 81.0 * last_drop * last_drop), -0.065 * opening);
		vec4 right = sample_crumble_piece(art_pixel, 2.0,
			vec2(24.0 * opening, 41.0 * first_drop + 128.0 * first_drop * first_drop), -0.18 * opening);
		return composite_pieces(left, middle, right, 1.0 - smoothstep(0.71, 1.0, breakup));
	}

	vec4 ink = sample_art(art_pixel);
	float load = smoothstep(0.0, 1.0, progress);
	float depth = art_pixel.y - walk_surface_y;
	vec2 distance_to_seams = art_pixel.x - crumble_seams(art_pixel.y);
	vec2 tips = mix(vec2(86.0, 68.0), vec2(175.0, 153.0), load);
	vec2 length_mask = 1.0 - smoothstep(tips - 14.0, tips + 10.0, vec2(depth));
	vec2 width = vec2(2.1, 1.8) + vec2(2.8, 2.5) * load;
	vec2 core = (1.0 - smoothstep(width * 0.4, width + 0.8, abs(distance_to_seams))) * length_mask;
	vec2 lip = (1.0 - smoothstep(vec2(0.35), vec2(2.25), abs(distance_to_seams - width - 1.05))) * length_mask;
	ink.rgb *= 1.0 - max(core.x, core.y) * mix(0.76, 0.94, load);
	ink.rgb += (0.055 + ink.rgb * 0.15) * max(lip.x, lip.y);
	return ink;
}

vec4 platform_art() {
	vec4 ink;
	if (breakup > 0.0) {
		float fall = breakup * (0.4 + 0.6 * breakup);
		float spread = smoothstep(0.0, 0.85, breakup);
		vec4 left = sample_piece(art_pixel, 0.0, vec2(-9.0 * spread, 26.0 * fall));
		vec4 middle = sample_piece(art_pixel, 1.0, vec2(-1.0 * spread, 10.0 * fall));
		vec4 right = sample_piece(art_pixel, 2.0, vec2(11.0 * spread, 33.0 * fall));
		ink = composite_pieces(left, middle, right, 1.0 - smoothstep(0.50, 1.0, breakup));
	} else {
		ink = sample_art(art_pixel);
	}
	if (animation_mode != 0 && progress > 0.0 && breakup < 1.0) {
		float stress = smoothstep(0.40, 0.99, progress);
		float pulse = countdown_pulse();
		vec2 distances = abs(art_pixel.x - seams(art_pixel.y));
		vec2 lines = 1.0 - smoothstep(vec2(0.45), vec2(1.8), distances);
		// Extend the hairline fractures down the rock face as the load builds.
		float depth = art_pixel.y - walk_surface_y;
		float first = lines.x * (1.0 - smoothstep(0.0, 22.0, depth - 125.0 * stress));
		float second = lines.y * (1.0 - smoothstep(0.0, 17.0, depth - 99.0 * stress));
		float crack = max(first, second * 0.75) * stress * (1.0 - breakup);
		float warning = mix(0.018, 0.105, smoothstep(0.33, 1.0, progress)) * pulse;
		float crack_shade = 0.36 + 0.12 * pulse;
		ink.rgb *= 1.0 - warning - crack * crack_shade;
	}
	return ink;
}

void fragment() {
	COLOR = (animation_mode == 1 ? crumble_art() : platform_art()) * tint;
}
