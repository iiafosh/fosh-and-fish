shader_type canvas_item;
// The backdrop, with wind in its trees, and the open sea around it. sway: how far each pixel moves (0 at the foot of a tree,
// 1 high up in it). deep: the colour of the open sea.
#include "vf_sea.gdshaderinc"

uniform sampler2D sway : filter_linear;
uniform sampler2D noise : filter_linear, repeat_enable;
uniform vec4 deep : source_color = vec4(0.15, 0.55, 0.62, 1.0);
uniform float wind = 1.0;

void fragment() {
	vec2 at = world_at(UV);
	vec2 uv = fold(at);
	float m = texture(sway, uv).r * wind;
	if (m > 0.004) {
		float t = TIME;
		float gust = 0.55 + 0.45 * sin(t * 0.43 + at.x * 5.0 + sin(t * 0.17) * 2.0);
		uv.x += m * gust * (sin(t * 1.5 + at.x * 31.0 + at.y * 17.0) * 0.0023 + sin(t * 3.1 + at.y * 61.0 + at.x * 23.0) * 0.0007);
		uv.y += m * gust * sin(t * 1.9 + at.x * 43.0) * 0.001;
	}
	vec4 bay = texture(TEXTURE, uv);
	// deeper and shallower patches, so that you see yourself get somewhere
	float patches = texture(noise, at * vec2(0.31, 0.27)).r * 0.65 + texture(noise, at * vec2(0.83, 0.71) + 0.37).r * 0.35;
	COLOR = mix(bay, vec4(deep.rgb * (0.8 + 0.4 * patches), 1.0), open_sea(at));
}
