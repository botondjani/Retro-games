shader_type canvas_item;
uniform vec2 size = vec2(1280.0, 720.0);
// Kincsbarlang háttér: sötét, egymásba illő kőtömbök (Voronoi) a pálya körül, szélein sötétedve.

vec2 h2(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453);
}

void fragment() {
	vec2 p = UV * size / 64.0;
	vec2 ip = floor(p);
	vec2 fp = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	vec2 id = ip;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 r = g + h2(ip + g) - fp;
			float d = dot(r, r);
			if (d < d1) {
				d2 = d1;
				d1 = d;
				id = ip + g;
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	float edge = smoothstep(0.02, 0.16, sqrt(d2) - sqrt(d1));
	float shade = 0.7 + 0.6 * h2(id).x;
	vec3 stone = vec3(0.095, 0.078, 0.065) * shade * (0.85 + 0.15 * (1.0 - fp.y));
	vec3 col = mix(vec3(0.03, 0.024, 0.02), stone, edge);
	vec2 v = (UV - 0.5) * vec2(1.1, 1.3);
	col *= clamp(1.05 - dot(v, v) * 1.6, 0.3, 1.0);
	COLOR = vec4(col, 1.0);
}
