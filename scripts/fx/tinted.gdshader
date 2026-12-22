// Baked models: texture alpha 0.2 marks the part the game recolours (skin on
// people, paint on cars); 0 would lose its colour in Godot's importer. Everything else keeps its baked colour.
shader_type spatial;
render_mode cull_disabled;

uniform sampler2D albedo : source_color, filter_linear_mipmap;
// The colour wanted and the one baked in. Their ratio is taken here because
// Compatibility and Forward+ hand shaders colours in different spaces.
uniform float detail_bias = 0.0;
uniform vec3 color : source_color = vec3(1.0);
uniform vec3 base : source_color = vec3(1.0);
uniform float roughness = 0.85;
// People carry a soft tint per corner: half the factor in rgb, roughness in alpha (people.py).
uniform bool tinted_corners = false;
// Under a helmet: hair above its rim is marked with uv v 0.25 (people.py
// under_helmet) and isn't drawn. Every row of the palette is the same colour.
uniform bool hide_marked = false;

void fragment() {
	if (hide_marked && UV.y < 0.375) {
		discard;
	}
	vec4 texel = texture(albedo, UV, detail_bias);
	ALBEDO = mix(min(texel.rgb * color / base, vec3(1.0)), texel.rgb, clamp((texel.a - 0.2) / 0.8, 0.0, 1.0));
	ROUGHNESS = roughness;
	if (tinted_corners) {
		ALBEDO = min(ALBEDO * COLOR.rgb * 2.0, vec3(1.0));
		ROUGHNESS = COLOR.a;
		RIM = 0.18;
		RIM_TINT = 0.6;
	}
}
