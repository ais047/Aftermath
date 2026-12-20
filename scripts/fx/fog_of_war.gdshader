// Fog of war, drawn as a full-screen quad on the camera (see FogOfWar).
// Rebuilds each pixel's world position from the depth buffer and looks it up in
// two top-down textures: what the operators see now (left alone), and what
// they have seen. In that one red is cleared (gray) and green is ever seen: green
// alone is a room that has to be cleared again (very dark). The rest is black.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, blend_mix, fog_disabled;

uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
uniform sampler2D screen_texture : hint_screen_texture, filter_nearest;
uniform sampler2D visible_now : filter_linear, repeat_disable;
uniform sampler2D explored : filter_linear, repeat_disable;
// World XZ rectangle the textures cover: x, z, width, depth.
uniform vec4 bounds = vec4(-40.0, -40.0, 80.0, 80.0);
uniform float strength : hint_range(0.0, 1.0) = 1.0;
// Brightness left of cleared but unwatched ground, and of reopened rooms.
uniform float cleared_light = 0.25;
uniform float reopened_light = 0.02;

// Averages the neighbours, or the edges show the texture's pixels.
vec2 soft(sampler2D map, vec2 uv) {
	vec2 pixel = 1.2 / vec2(textureSize(map, 0));
	vec2 sum = vec2(0.0);
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			sum += texture(map, uv + vec2(float(x), float(y)) * pixel).rg;
		}
	}
	return sum / 9.0;
}

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float depth = texture(depth_texture, SCREEN_UV).r;
	vec3 color = texture(screen_texture, SCREEN_UV).rgb;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	// OpenGL's depth runs -1 to 1.
	depth = depth * 2.0 - 1.0;
#endif
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	view.xyz /= view.w;
	vec3 world = (INV_VIEW_MATRIX * vec4(view.xyz, 1.0)).xyz;
	vec2 uv = (world.xz - bounds.xy) / bounds.zw;
	float seen = 0.0;
	vec2 known = vec2(1.0);
	if (uv.x >= 0.0 && uv.x <= 1.0 && uv.y >= 0.0 && uv.y <= 1.0) {
		// Sharpened, so it's plain where the view ends.
		seen = smoothstep(0.3, 0.7, soft(visible_now, uv).r);
		known = smoothstep(vec2(0.3), vec2(0.7), soft(explored, uv));
	}
	float gray = dot(color, vec3(0.2126, 0.7152, 0.0722));
	float light = mix(reopened_light * known.g, cleared_light, known.r);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	// OpenGL works in sRGB here, where the same factor looks much darker.
	light = pow(light, 1.0 / 2.2);
#endif
	ALBEDO = vec3(gray * light);
	ALPHA = (1.0 - seen) * strength;
}
