// Fog of war, drawn as a full-screen quad on the camera (see FogOfWar).
// Rebuilds each pixel's world position from the depth buffer and darkens it
// by two top-down textures: what the operators see now, and what they have
// ever seen.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, blend_mix, fog_disabled;

uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
uniform sampler2D visible_now : filter_linear, repeat_disable;
uniform sampler2D explored : filter_linear, repeat_disable;
// World XZ rectangle the textures cover: x, z, width, depth.
uniform vec4 bounds = vec4(-40.0, -40.0, 80.0, 80.0);
uniform float strength : hint_range(0.0, 1.0) = 1.0;
// Darkness of explored-but-not-visible and of never-seen ground.
uniform float remembered = 0.4;
uniform float unknown = 0.88;
uniform vec3 tint = vec3(0.02, 0.03, 0.05);

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float depth = texture(depth_texture, SCREEN_UV).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	view.xyz /= view.w;
	vec3 world = (INV_VIEW_MATRIX * vec4(view.xyz, 1.0)).xyz;
	vec2 uv = (world.xz - bounds.xy) / bounds.zw;
	float seen = 0.0;
	float known = 1.0;
	if (uv.x >= 0.0 && uv.x <= 1.0 && uv.y >= 0.0 && uv.y <= 1.0) {
		seen = texture(visible_now, uv).r;
		known = texture(explored, uv).r;
	}
	float dark = mix(unknown, remembered, known) * (1.0 - seen);
	ALBEDO = tint;
	ALPHA = dark * strength;
}
