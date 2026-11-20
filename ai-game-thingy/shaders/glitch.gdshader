// Paranoia corruption: row tearing, chroma split, dead-pixel speckle. amount 0..1.
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform float amount = 0.0;

float h(float n) { return fract(sin(n) * 43758.5453); }

void fragment() {
	vec2 uv = SCREEN_UV;
	float t = floor(TIME * 9.0);
	float row = floor(uv.y * 360.0 / 4.0);
	float r = h(row * 12.9898 + t * 78.233);
	if (r > 1.0 - amount * 0.18) {
		uv.x += (h(row + t) - 0.5) * 0.08 * amount;
	}
	float ca = 0.0035 * amount;
	vec3 c;
	c.r = texture(screen_tex, uv + vec2(ca, 0.0)).r;
	c.g = texture(screen_tex, uv).g;
	c.b = texture(screen_tex, uv - vec2(ca, 0.0)).b;
	vec2 px = floor(SCREEN_UV * vec2(640.0, 360.0));
	float n = h(dot(px, vec2(12.98, 78.23)) + t);
	if (n > 1.0 - amount * 0.012) {
		c = vec3(1.0, 0.18, 0.2);
	}
	// faint red cast as it gets worse
	c = mix(c, c * vec3(1.15, 0.85, 0.85), amount * 0.5);
	COLOR = vec4(c, 1.0);
}
