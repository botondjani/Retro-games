shader_type canvas_item;
// Labda kaland háttér: színátmenetes ég, nap, sodródó felhők és két réteg parallax domb.
uniform vec2 size = vec2(1280.0, 720.0);
uniform vec2 cam = vec2(0.0);  // kamera pozíció (világ px), a parallaxhoz
uniform vec3 top : source_color = vec3(0.24, 0.6, 0.95);
uniform vec3 bottom : source_color = vec3(0.75, 0.92, 1.0);
uniform vec3 hill_far : source_color = vec3(0.47, 0.75, 0.62);
uniform vec3 hill_near : source_color = vec3(0.33, 0.66, 0.38);

float hash(float n) { return fract(sin(n) * 43758.5453); }
float noise1(float x) { float i = floor(x); float f = fract(x); return mix(hash(i), hash(i + 1.0), f * f * (3.0 - 2.0 * f)); }
float hash2(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i), hash2(i + vec2(1, 0)), u.x), mix(hash2(i + vec2(0, 1)), hash2(i + vec2(1, 1)), u.x), u.y);
}

float near_h(float lx) {
	float x2 = lx / 160.0;
	return size.y * (0.78 - 0.12 * noise1(x2 + 7.0) - 0.04 * noise1(x2 * 3.1));
}

vec3 tree(vec3 col, float lx, float py, float id) {
	float has = step(0.45, hash(id * 3.7));  // nem minden cellában van fa
	float tx = id * 180.0 + 40.0 + hash(id + 3.1) * 100.0;
	float g = near_h(tx);
	float cr = 20.0 + hash(id + 9.2) * 10.0;
	vec2 cc = vec2(tx, g - 26.0 - cr * 0.6);
	vec3 leaf = hill_near * (0.82 + 0.1 * smoothstep(cr, -cr, (lx - tx) + (py - cc.y)));
	float trunk = step(abs(lx - tx), 3.0) * step(cc.y, py) * step(py, g + 4.0);
	col = mix(col, vec3(0.36, 0.25, 0.16), trunk * has);
	col = mix(col, leaf, (1.0 - smoothstep(cr - 1.0, cr + 1.0, length(vec2(lx, py) - cc))) * has);
	col = mix(col, leaf * 1.06, (1.0 - smoothstep(cr * 0.7 - 1.0, cr * 0.7 + 1.0, length(vec2(lx, py) - cc - vec2(cr * 0.55, cr * 0.25)))) * has);
	return col;
}

void fragment() {
	vec2 px = UV * size;
	vec3 col = mix(top, bottom, smoothstep(0.0, 0.85, UV.y));
	// nap fényudvarral
	vec2 sp = vec2(size.x * 0.8, size.y * 0.18);
	float d = length(px - sp);
	col += vec3(1.0, 0.95, 0.7) * 0.45 * exp(-d / 140.0);
	col = mix(col, vec3(1.0, 0.97, 0.78), 1.0 - smoothstep(44.0, 47.0, d));
	// felhők (lassan sodródnak, enyhe parallax)
	vec2 cp = (px + vec2(cam.x * 0.1 + TIME * 12.0, 0.0)) / vec2(260.0, 70.0);
	float c = vnoise(cp) * 0.6 + vnoise(cp * 2.1) * 0.3 + vnoise(cp * 4.3) * 0.1;
	c = smoothstep(0.58, 0.72, c) * smoothstep(0.62, 0.15, UV.y);
	col = mix(col, vec3(1.0), c * 0.9);
	// távoli és közeli dombok
	float x1 = (px.x + cam.x * 0.2) / 220.0;
	float h1 = size.y * (0.62 - 0.1 * noise1(x1) - 0.05 * noise1(x1 * 2.7));
	col = mix(col, mix(hill_far, bottom, 0.25 * smoothstep(h1 + 200.0, h1, px.y)), smoothstep(h1 - 1.0, h1 + 1.0, px.y));
	float lx = px.x + cam.x * 0.4;
	float h2 = near_h(lx);
	// fák a közeli dombokon: a szomszédos 3 cella fáját nézzük (ciklus és continue nélkül,
	// mert egyes telefonos GPU-meghajtók ezt rosszul kezelik)
	float tc = floor(lx / 180.0);
	col = tree(col, lx, px.y, tc - 1.0);
	col = tree(col, lx, px.y, tc);
	col = tree(col, lx, px.y, tc + 1.0);
	col = mix(col, hill_near * (1.0 - 0.25 * smoothstep(h2, h2 + 220.0, px.y)), smoothstep(h2 - 1.0, h2 + 1.0, px.y));
	COLOR = vec4(col, 1.0);
}
