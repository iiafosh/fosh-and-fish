// The sea is bigger than the bay in the picture. view: what's on the screen, in pictures (0..1 is the picture itself).
uniform vec4 view = vec4(0.0, 0.0, 1.0, 1.0);

vec2 world_at(vec2 uv) { return view.xy + uv * view.zw; }

// past its sides and below it, the picture goes on mirrored: the coast has no end
vec2 fold(vec2 p) { return vec2(1.0 - abs(1.0 - abs(p.x)), 1.0 - abs(1.0 - p.y)); }

// 0 in the bay .. 1 out on the open sea, where there's no picture any more
float open_sea(vec2 p) { return smoothstep(0.95, 1.14, p.y); }
