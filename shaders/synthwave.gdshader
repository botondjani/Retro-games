shader_type canvas_item;
// Főmenü háttér: színátmenetes ég csillagokkal, csíkos nap és mozgó perspektivikus rács.
uniform vec2 size = vec2(1280.0, 720.0);
uniform float horizon = 0.64;

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void fragment() {
	vec2 uv = UV;
	float aspect = size.x / size.y;
	vec3 col;
	if (uv.y < horizon) {
		float t = uv.y / horizon;
		col = mix(vec3(0.05, 0.03, 0.17), vec3(0.62, 0.13, 0.48), pow(t, 1.8));
		vec2 cell = uv * size / 9.0;  // ~9 px-es cellák, cellánként legfeljebb egy apró csillag
		vec2 g = floor(cell);
		float h = hash(g);
		vec2 f = fract(cell) - 0.5 - (vec2(hash(g + 1.7), hash(g + 9.3)) - 0.5) * 0.5;
		float tw = 0.55 + 0.45 * sin(TIME * 2.5 + h * 60.0);
		col += vec3(step(0.982, h) * smoothstep(0.22, 0.04, length(f)) * (1.0 - t) * tw);
		// nap
		vec2 p = (uv - vec2(0.5, horizon - 0.06)) * vec2(aspect, 1.0);
		float r = 0.27;
		float d = length(p);
		float sy = (p.y + r) / (2.0 * r);  // 0 fent, 1 lent
		vec3 sun = mix(vec3(1.0, 0.86, 0.3), vec3(1.0, 0.25, 0.55), clamp(sy, 0.0, 1.0));
		float stripes = step(0.5, fract(sy * 9.0 - TIME * 0.35)) + step(sy, 0.48);
		float body = (1.0 - smoothstep(r - 0.004, r, d)) * clamp(stripes, 0.0, 1.0);
		col += vec3(1.0, 0.3, 0.55) * 0.35 * exp(-max(d - r, 0.0) * 9.0);
		col = mix(col, sun, body);
	} else {
		float y = uv.y - horizon;
		float z = 0.09 / y;
		float x = (uv.x - 0.5) * aspect * z;
		vec2 grid = vec2(x * 2.2, z * 1.4 + TIME * 0.8);
		vec2 f = abs(fract(grid) - 0.5) / fwidth(grid);
		float line = 1.0 - min(min(f.x, f.y), 1.0);
		float fade = smoothstep(0.0, 0.12, y);
		col = mix(vec3(0.07, 0.02, 0.14), vec3(0.16, 0.03, 0.22), y * 2.0);
		col += vec3(1.0, 0.3, 0.8) * line * (0.25 + 0.75 * fade);
		col += vec3(1.0, 0.35, 0.6) * 0.45 * exp(-y * 40.0);  // fénycsík a horizonton
	}
	COLOR = vec4(col, 1.0);
}
