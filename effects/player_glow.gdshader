shader_type canvas_item;

group_uniforms body_glow;

uniform bool glow_enabled = true;
uniform vec4 glow_color : source_color = vec4(0.58, 0.83, 1.0, 1.0);
uniform float glow_radius : hint_range(0.0, 48.0, 0.5) = 20.0;
uniform float glow_intensity : hint_range(0.0, 2.0, 0.01) = 1.0;
uniform float rim_width : hint_range(0.0, 12.0, 0.5) = 3.0;
uniform float rim_intensity : hint_range(0.0, 1.0, 0.01) = 0.65;
uniform float body_brightness : hint_range(0.0, 0.5, 0.01) = 0.05;

#include "res://effects/eye_glow.gdshaderinc"

varying vec2 sprite_uv;
varying vec4 sprite_modulate;

void vertex() {
	float padding = glow_enabled ? max(glow_radius, rim_width) : 0.0;
	// Expand the centered sprite quad so the halo can extend past the frame edges.
	VERTEX += sign(VERTEX) * padding;
	sprite_uv = UV + (UV * 2.0 - 1.0) * padding * TEXTURE_PIXEL_SIZE;
	sprite_modulate = COLOR;
}

float inside_texture(vec2 uv) {
	vec2 inside = step(vec2(0.0), uv) * step(uv, vec2(1.0));
	return inside.x * inside.y;
}

#define SAMPLE_ALPHA(uv) (texture(TEXTURE, (uv)).a * inside_texture(uv))

void fragment() {
	vec4 base = texture(TEXTURE, sprite_uv);
	base.a *= inside_texture(sprite_uv);
	vec3 body = base.rgb;
	float visible_halo = 0.0;
	if (glow_enabled) {
		float near_alpha = 0.0;
		float middle_alpha = 0.0;
		float far_alpha = 0.0;
		float edge_alpha = 1.0;
		for (int i = 0; i < 12; i++) {
			float angle = float(i) * TAU / 12.0;
			vec2 direction = vec2(cos(angle), sin(angle)) * TEXTURE_PIXEL_SIZE;
			if (base.a < 1.0 && glow_radius > 0.0) {
				near_alpha += SAMPLE_ALPHA(sprite_uv + direction * glow_radius * 0.25);
				middle_alpha += SAMPLE_ALPHA(sprite_uv + direction * glow_radius * 0.55);
				far_alpha += SAMPLE_ALPHA(sprite_uv + direction * glow_radius * 0.90);
			}
			if (base.a > 0.0 && rim_width > 0.0) {
				edge_alpha = min(edge_alpha, SAMPLE_ALPHA(sprite_uv + direction * rim_width));
			}
		}
		float halo = (near_alpha * 0.50 + middle_alpha * 0.35 + far_alpha * 0.15) / 12.0;
		float halo_alpha = clamp(halo * glow_intensity * glow_color.a, 0.0, 1.0);
		float rim = clamp((base.a - edge_alpha) * rim_intensity * glow_color.a, 0.0, 1.0);
		body = mix(base.rgb, glow_color.rgb, rim);
		body = clamp(body + glow_color.rgb * body_brightness * glow_color.a, vec3(0.0), vec3(1.0));
		visible_halo = halo_alpha * (1.0 - base.a);
	}
	if (eye_glow_enabled && base.a > 0.0) {
		body = APPLY_EYE_GLOW(sprite_uv, base, body);
	}
	// Composite the sprite over its halo, then apply scene/animation modulation once.
	float alpha = base.a + visible_halo;
	vec3 rgb = (body * base.a + glow_color.rgb * visible_halo) / max(alpha, 0.0001);
	COLOR = vec4(rgb, alpha) * sprite_modulate;
}
