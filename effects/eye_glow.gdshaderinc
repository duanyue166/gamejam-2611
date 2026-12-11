group_uniforms eye_glow;

uniform bool eye_glow_enabled = true;
uniform vec4 eye_glow_color : source_color = vec4(1.0, 0.44, 0.46, 1.0);
uniform float eye_glow_intensity : hint_range(0.0, 1.0, 0.01) = 0.45;
uniform float eye_glow_radius : hint_range(0.0, 12.0, 0.5) = 4.0;
uniform float eye_glow_halo_strength : hint_range(0.0, 1.0, 0.01) = 0.18;

group_uniforms;

float eye_glow_mask(vec4 pixel) {
	// The irises are brighter and more saturated than the character's other red accents.
	float red = smoothstep(0.80, 0.90, pixel.r);
	float saturation = smoothstep(0.29, 0.41, pixel.r - max(pixel.g, pixel.b));
	return red * saturation * pixel.a;
}

// Sample the built-in sprite texture in fragment scope for all rendering backends.
#define EYE_SAMPLE(uv, x, y) eye_glow_mask(texture(TEXTURE, (uv) + vec2(x, y) * TEXTURE_PIXEL_SIZE * eye_glow_radius))
#define EYE_HALO(uv) ( \
	EYE_SAMPLE(uv, 1.0, 0.0) + EYE_SAMPLE(uv, -1.0, 0.0) + \
	EYE_SAMPLE(uv, 0.0, 1.0) + EYE_SAMPLE(uv, 0.0, -1.0) + \
	EYE_SAMPLE(uv, 0.7071, 0.7071) + EYE_SAMPLE(uv, -0.7071, 0.7071) + \
	EYE_SAMPLE(uv, 0.7071, -0.7071) + EYE_SAMPLE(uv, -0.7071, -0.7071) \
) / 8.0
#define APPLY_EYE_GLOW(uv, base, body) apply_eye_glow(base, body, \
	eye_glow_radius > 0.0 && eye_glow_halo_strength > 0.0 ? EYE_HALO(uv) : 0.0)

vec3 apply_eye_glow(vec4 base, vec3 body, float halo) {
	float eye = eye_glow_mask(base);
	vec3 eye_color = mix(base.rgb, eye_glow_color.rgb, eye_glow_intensity * eye_glow_color.a);
	vec3 body_with_halo = mix(body, eye_glow_color.rgb, halo * eye_glow_halo_strength * eye_glow_color.a);
	return mix(body_with_halo, eye_color, eye);
}
