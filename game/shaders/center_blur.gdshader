shader_type canvas_item;
// Blurs whatever is drawn behind this node: strongest in the center,
// fading to sharp toward the edges. Put it on a Full Rect ColorRect.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float center_blur : hint_range(0.0, 6.0) = 4.0;  // blur strength in the center
uniform float edge_blur : hint_range(0.0, 6.0) = 0.0;    // blur strength at the edges
uniform float reach : hint_range(0.2, 1.6) = 1.0;        // how far out the blur spreads (1 = to the edges)
uniform float softness : hint_range(0.05, 1.0) = 0.8;    // how gradual the fade is
uniform vec4 tint : source_color = vec4(0.0, 0.0, 0.0, 0.0); // optional darken/tint in the blurred area (raise alpha)

void fragment() {
	vec2 uv = SCREEN_UV;
	float dist = length((uv - 0.5) * 2.0);  // 0 in the center, ~1 at the edges
	float t = 1.0 - smoothstep(reach * (1.0 - softness), reach, dist);
	float lod = mix(edge_blur, center_blur, t);

	// A few samples at the blurred level for a smoother result
	vec2 px = SCREEN_PIXEL_SIZE * exp2(lod);
	vec4 c = textureLod(screen_tex, uv, lod) * 0.4;
	c += textureLod(screen_tex, uv + vec2( px.x, 0.0), lod) * 0.15;
	c += textureLod(screen_tex, uv + vec2(-px.x, 0.0), lod) * 0.15;
	c += textureLod(screen_tex, uv + vec2(0.0,  px.y), lod) * 0.15;
	c += textureLod(screen_tex, uv + vec2(0.0, -px.y), lod) * 0.15;

	COLOR = vec4(mix(c.rgb, tint.rgb, tint.a * t), 1.0);
}
