shader_type canvas_item;
// Kőlapos padló: nagy kőlapok fugákkal, lapnként eltérő árnyalat, finom zaj és sötét szélek.
uniform vec2 size = vec2(1280.0, 720.0);
uniform vec3 tint : source_color = vec3(0.62, 0.5, 0.34);
uniform float slab = 150.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

void fragment() {
	vec2 px = UV * size;
	vec2 cell = px / slab;
	cell.x += step(1.0, mod(floor(cell.y), 2.0)) * 0.5;  // eltolt sorok
	vec2 id = floor(cell);
	vec2 f = fract(cell);
	float n = vnoise(px / 9.0) * 0.5 + vnoise(px / 37.0) * 0.5;
	vec3 col = tint * (0.82 + 0.22 * hash(id) + 0.16 * (n - 0.5));
	float e = min(min(f.x, f.y), min(1.0 - f.x, 1.0 - f.y)) * slab;  // távolság a fugától px-ben
	col *= mix(0.55, 1.0, smoothstep(1.5, 4.0, e));
	col *= 1.0 + 0.08 * (smoothstep(6.0, 3.0, f.y * slab) - smoothstep(6.0, 3.0, (1.0 - f.y) * slab));  // élfény fent, árnyék lent
	vec2 v = UV - 0.5;
	col *= 1.0 - dot(v, v) * 1.1;  // vignetta
	COLOR = vec4(col, 1.0);
}
