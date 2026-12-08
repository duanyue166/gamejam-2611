shader_type canvas_item;

uniform float wave_height : hint_range(0.0, 5.0, 0.1) = 3.2;
uniform float wave_length : hint_range(120.0, 900.0, 1.0) = 360.0;
uniform float flow_speed : hint_range(0.0, 140.0, 1.0) = 46.0;
uniform float surface_glint : hint_range(0.0, 0.5, 0.01) = 0.32;
uniform float underwater_shimmer : hint_range(0.0, 0.12, 0.005) = 0.04;

const float TILE_HEIGHT = 128.0;
const float ATLAS_ROWS = 6.0;

varying vec2 world_position;
varying vec4 tile_tint;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	tile_tint = COLOR;
}

void fragment() {
	// Godot adds one texel on each edge when it builds the padded tile atlas.
	float row_stride = round(1.0 / (TEXTURE_PIXEL_SIZE.y * ATLAS_ROWS));
	float padding = (row_stride - TILE_HEIGHT) * 0.5;
	float atlas_y = UV.y / TEXTURE_PIXEL_SIZE.y;
	float tile_y = mod(atlas_y, row_stride) - padding;

	// World-space phase keeps the waves continuous across tiles and render quadrants.
	float travel = TIME * flow_speed;
	float phase = (world_position.x - travel) * TAU / wave_length;
	float cross_wave = (world_position.x + travel * 0.55) * TAU / (wave_length * 0.57);
	float wave = 0.72 * sin(phase) + 0.28 * sin(cross_wave);
	// Fade to zero before reaching the rows above or below the tile.
	float wave_mask = smoothstep(0.0, 7.0, tile_y) * (1.0 - smoothstep(16.0, 45.0, tile_y));
	float warped_y = clamp(tile_y - wave * wave_height * wave_mask, 0.0, TILE_HEIGHT);
	vec2 ripple_uv = vec2(UV.x, UV.y + (warped_y - tile_y) * TEXTURE_PIXEL_SIZE.y);
	vec4 water = texture(TEXTURE, ripple_uv);

	// The bright strokes in the painted atlas mark the exposed water surface.
	float painted_surface = smoothstep(0.76, 0.88, water.g);
	float glint = smoothstep(0.35, 0.93, 0.67 * sin(phase + 1.1) + 0.33 * sin(cross_wave));
	water.rgb = mix(water.rgb, vec3(0.79, 1.0, 0.97), painted_surface * glint * surface_glint);

	float current = sin(world_position.y * 0.075 + 1.35 * sin(phase) + travel * 0.018);
	float shimmer = smoothstep(0.35, 0.96, current) * (0.5 + 0.5 * sin(cross_wave));
	water.rgb += vec3(0.45, 0.95, 1.0) * shimmer * underwater_shimmer * (1.0 - painted_surface);
	COLOR = water * tile_tint;
}
