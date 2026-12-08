shader_type canvas_item;
render_mode unshaded;

uniform vec2 area_size = vec2(1.0);
uniform vec2 source_position;
uniform float elapsed;

varying vec2 local_position;

float hash_cell(vec2 cell) {
	vec3 p = fract(vec3(cell.xyx) * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float value_noise(vec2 point) {
	vec2 cell = floor(point);
	vec2 blend = fract(point);
	blend = blend * blend * (3.0 - 2.0 * blend);
	return mix(
		mix(hash_cell(cell), hash_cell(cell + vec2(1.0, 0.0)), blend.x),
		mix(hash_cell(cell + vec2(0.0, 1.0)), hash_cell(cell + vec2(1.0, 1.0)), blend.x),
		blend.y
	);
}

void vertex() {
	local_position = VERTEX;
}

void fragment() {
	vec2 point = local_position / 215.0 - vec2(1.05, -1.65) * elapsed;
	vec2 curl = vec2(value_noise(point * 0.72), value_noise(point * 0.72 + vec2(5.4, 9.2)));
	vec2 billows = point + (curl - 0.5) * 1.45;
	float cloud = 0.70 * value_noise(billows) + 0.23 * value_noise(billows * 2.15)
		+ 0.07 * value_noise(billows * 5.1);
	float wisps = value_noise(billows * vec2(0.72, 2.4) + vec2(4.1, -elapsed));

	// The leading edge grows out from the mechanism and reaches the smoke area before the swap.
	vec2 spread = vec2(0.84, 1.0);
	float reach = length((area_size * 0.5 + abs(source_position)) * spread);
	float travel = min(elapsed / 0.40, 1.0);
	float radius = mix(55.0, reach + 270.0, travel * travel);
	float distance_from_source = length((local_position - source_position) * spread);
	float turbulence = mix(85.0, 420.0, smoothstep(100.0, 620.0, radius));
	float front = radius - distance_from_source + (cloud - 0.5) * turbulence;
	float leading_edge = smoothstep(-0.20 * turbulence, 0.33 * turbulence, front);

	// Fade into the perimeter and erode the thinner wisps first during the reveal.
	vec2 distance_to_edge = area_size * 0.5 - abs(local_position);
	float edge = min(distance_to_edge.x, distance_to_edge.y);
	float feather = min(min(area_size.x, area_size.y) * 0.22, 210.0);
	float perimeter = smoothstep(0.0, mix(0.45, 1.12, cloud) * feather, edge);
	float erosion = mix(-0.10, 0.94, smoothstep(0.43, 1.0, elapsed));
	float density = smoothstep(erosion - 0.13, erosion + 0.13, cloud * 0.82 + wisps * 0.18);
	float veil = 0.17 * smoothstep(0.48, 0.66, wisps);
	float alpha = smoothstep(0.0, 0.073, elapsed) * leading_edge * perimeter * max(density, veil);
	alpha *= 1.0 - smoothstep(0.81, 1.0, elapsed);

	// Muted ink and dusty highlights echo the layered ruins and painted sky.
	vec3 shadow = vec3(0.23, 0.20, 0.28);
	vec3 midtone = vec3(0.43, 0.38, 0.48);
	vec3 highlight = vec3(0.66, 0.60, 0.62);
	float light = cloud * 0.78 + wisps * 0.22;
	vec3 ink = mix(shadow, midtone, smoothstep(0.27, 0.51, light));
	ink = mix(ink, highlight, smoothstep(0.52, 0.68, light));
	float rim = smoothstep(-30.0, 80.0, front) * (1.0 - smoothstep(105.0, 270.0, front));
	ink = mix(ink, highlight, rim * 0.30);
	float paper = hash_cell(floor(local_position / 2.4)) - 0.5;
	ink += paper * 0.054;
	COLOR = vec4(ink, alpha);
}
