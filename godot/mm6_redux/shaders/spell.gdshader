shader_type spatial;
// Fire, ice, lightning, smoke, poison and stars: what spells send and leave behind that has no
// shape of its own, drawn on a square that faces the camera instead of the game's pictures
// (missile.gd, which says what each looks like).  How large it is, how far on it is and its
// colours are those of the game's pictures; what it is made of is noise.
render_mode unshaded, blend_premul_alpha, skip_vertex_transform, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

const int BALL = 0;         // a burning ball; with `rise` its flames stream up from it
const int CLOUD = 1;        // an explosion that swells, cools and thins out
const int FLAME = 2;        // a fire that licks up and breaks into sparks
const int RAYS = 3;         // bolts (`bend`) or straight rays out of a bright middle
const int SPLASH = 4;       // drops flung out on all sides
const int STARS = 5;        // four-pointed stars, or round lights (`globe`) that get their points at the end

uniform int shape = 0;
uniform vec3 colours[6] : source_color;     // from the coldest and darkest to the hottest
uniform vec3 speck : source_color = vec3(1.0);
uniform float age = 0.0;        // how far on the game's animation is, 0 to 1
uniform float clock = 0.0;      // seconds
uniform float seed = 0.0;       // no two alike
uniform vec2 quad = vec2(1.0);  // the square, in metres, as are
uniform float middle = 0.0;     // how far above the middle of the square what is drawn has its own, and
uniform float radius = 0.5;     // half its height
uniform float wide = 1.0;       // its width to its height
uniform float tongue = 0.3;     // how far flames eat into the edge
uniform float rise = 0.0;
uniform float bend = 1.0;
uniform int rays = 15;          // as many of them, or of the stars
uniform float least = 0.6;      // the shortest of them, to the longest
uniform float thick = 1.0;      // how thick they are
uniform float core = 0.0;       // a round glow in their middle, this share of the radius, and twice that at the beginning
uniform float kindle = 0.0;     // how much colder they begin
uniform float hot = 0.8;        // how hot an explosion begins
uniform float arcs = 0.0;       // lightning over a ball or in a cloud
uniform float hollow = 0.0;     // how much of a ball is open, but for shreds, so that only its shell burns
uniform float specks = 0.0;     // how thickly bright specks are strewn
uniform float ring = 0.0;       // a flat ring that runs outwards
uniform float star = 0.05;      // how far the points of the largest star reach, to the side of the square
uniform float twinkle = 0.0;    // how much smaller they are at times
uniform float thin = 0.0;       // the share of them that is gone at the end,
uniform float gather = 0.0;     // or not there yet at the beginning
uniform float globe = 0.0;      // half the height of the largest light, to the radius
uniform float smoke = 0.8;      // how much its cold parts hide
uniform sampler2D depth : hint_depth_texture, repeat_disable, filter_nearest;

const float PULL = 0.6;         // it is drawn this share of its radius nearer, in front of whom it hits, without looking larger
const float SOFT = 0.35;        // and fades into what it touches over this share

float hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

float fbm(vec3 p, int octaves) {
	float sum = 0.0;
	float high = 0.5;
	for (int i = 0; i < octaves; i++) {
		sum += high * noise(p);
		p = p * 2.03 + 11.7;
		high *= 0.5;
	}
	return sum / (1.0 - 2.0 * high);
}

vec3 colour(float heat) {
	float at = clamp(heat, 0.0, 1.0) * 5.0;
	int k = min(int(at), 4);
	return mix(colours[k], colours[k + 1], at - float(k));
}

// Thin lines of lightning through `q`, that jump to other places many times a second.
float lightning(vec3 q) {
	float beat = floor(clock * 12.0) * 7.3 + seed;
	return smoothstep(0.035, 0.0, abs(fbm(q + beat, 4) - 0.5));
}

void vertex() {
	vec3 mid = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 at = mid + vec3(VERTEX.xy * quad, 0.0);
	VERTEX = at * (1.0 - min(PULL * radius / max(length(mid), 0.01), 0.6));     // towards the camera: the same place in the picture
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec2 p = (vec2(UV.x - 0.5, 0.5 - UV.y) * quad - vec2(0.0, middle)) / max(radius, 0.005);
	p.x /= wide;
	float r = length(p);
	if (r > 1.6) {      // nothing of it reaches so far
		discard;
	}
	vec2 way = r > 0.001 ? p / r : vec2(0.0, 1.0);
	float heat = 0.0;       // where in the colours
	float cover = 0.0;      // how much there is of it here
	float hides = 1.0;      // and how much of what is behind that hides, if it is cold

	if (shape == BALL) {
		float share = 1.0 / (1.0 + rise);       // the ball itself: the rest is its flames
		vec2 b = (p + vec2(0.0, 1.0 - share)) / share;
		float up = max(b.y, 0.0);
		float e = length(vec2(b.x, b.y > 0.0 ? b.y / (1.0 + 2.6 * rise) : b.y));
		float z = sqrt(max(1.0 - min(dot(b, b), 1.0), 0.0));
		vec3 q = vec3(b, z) * 2.1 + vec3(seed, -clock * (1.0 + 3.0 * rise), clock * 0.8);
		float warp = fbm(q + 3.1, 4);
		float f = fbm(q * 1.4 + warp * 2.4, 6);
		float lick = fbm(vec3(normalize(b + 0.0001) * 2.4, e * 1.8 - clock * 2.6 + seed), 5);
		float eaten = (tongue + rise * smoothstep(0.2, 1.6, up)) * lick * 1.3;
		cover = smoothstep(1.08, 0.88, e + eaten - tongue * 0.6);
		heat = clamp((f - 0.5) * 2.0 + 0.44 + z * 0.12 - (1.0 - z) * 0.08 - rise * up * 0.20, 0.0, 1.0);
		heat = mix(heat, heat * 0.72, arcs) + arcs * lightning(vec3(b, z) * 1.3);
		hides = mix(smoke, 1.0, z);
		if (hollow > 0.0) {
			cover *= smoothstep(hollow - 0.25, hollow + 0.1, e + (f - 0.5) * 1.6 + arcs * lightning(vec3(b, z) * 1.3));
		}
	} else if (shape == CLOUD) {
		vec3 q = vec3(p * mix(1.9, 1.5, age), seed + clock * 0.6);
		float warp = fbm(q + 5.2, 4);
		float f = fbm(q + vec3(warp * 2.2, warp * 1.7, 0.0), 6);
		float d = 1.03 + (f - 0.5) * 1.0 - length(p * vec2(1.0 + ring * age * 0.9, 1.0 + ring * age * 0.15));      // inside a ring what is left stands up
		cover = smoothstep(0.0, 0.10, d);
		float hole = mix(1.1, 0.68, smoothstep(0.6, 1.0, age));       // it breaks up from its edge, and stays thick where it is
		cover *= smoothstep(hole + 0.04, hole - 0.04, f + r * 0.16);
		heat = clamp(hot - age * (hot - 0.36) + (f - 0.5) * mix(1.0, 1.9, smoothstep(0.0, 0.5, age)) - r * r * 0.28, 0.0, 1.0);
		heat += arcs * lightning(vec3(p * 1.2, 1.0)) * smoothstep(0.9, 0.3, r) * smoothstep(0.0, 0.2, age) * smoothstep(0.95, 0.6, age);
		hides = smoke;
		if (ring > 0.0) {
			float e = length(vec2(p.x, p.y * 5.0 + 0.15)) / 1.6;
			float at = smoothstep(0.09, 0.06, abs(e - mix(0.25, 0.92, age))) * smoothstep(0.02, 0.15, age) * ring;
			at *= max(step(p.y, -0.03), step(cover, 0.5));      // behind the cloud it is hidden
			cover = max(cover, at);
			heat = mix(heat, 0.02 + 0.22 * f, at);
		}
	} else if (shape == FLAME) {
		vec3 q = vec3(p.x * 2.6, p.y * 1.25 - clock * 2.4, seed + clock * 0.4);
		float warp = fbm(q + 2.0, 3);
		float f = fbm(q + vec3(warp * 1.4, warp * 0.8, 0.0), 6);
		float d = 1.02 - length(vec2(p.x * mix(2.2, 1.15, smoothstep(0.0, 0.6, age)) * (1.0 + 0.35 * max(p.y, 0.0)), p.y * mix(1.2, 1.0, age))) + (f - 0.52) * mix(1.2, 3.4, age) - age * 0.34;
		cover = smoothstep(0.0, 0.16, d);
		heat = clamp(0.34 + d * 0.40 + (f - 0.5) * 1.5 - max(p.y, 0.0) * 0.18, 0.0, 1.0);
		hides = smoke;
	} else if (shape == RAYS) {
		float turn = atan(p.y, p.x);
		float beat = floor(clock * 14.0) * step(0.01, bend) + seed;
		for (int i = 0; i < rays; i++) {
			float n = float(i);
			float far = mix(least, 1.12, hash(vec3(n, 3.0, beat)));
			float at = (n + bend * 0.7 * hash(vec3(n, 1.0, seed))) * TAU / float(rays);
			float crook = bend * ((fbm(vec3(r * 4.0, n * 7.0, beat), 3) - 0.5) * 0.8 + (noise(vec3(r * 20.0, n * 3.0, beat)) - 0.5) * 0.12);
			float off = abs(mod(turn - at - crook + PI, TAU) - PI) * r;
			heat += smoothstep(far, far * 0.8, r) * 0.016 * thick / (off + 0.009 * thick) * mix(1.0, 0.7, r / far);
		}
		heat += 0.09 / (r * r * 14.0 + 0.05);
		heat = (1.0 - exp(-heat)) * (1.0 - kindle * smoothstep(0.5, 0.0, age));
		cover = smoothstep(0.10, 0.55, heat) * smoothstep(1.2, 1.05, r);
		if (core > 0.0) {
			float e = r / (core * mix(2.0, 1.0, smoothstep(0.0, 0.33, age))) + 0.35 * fbm(vec3(way * 5.0, seed + clock * 3.0), 3);
			heat = max(heat, smoothstep(1.35, 0.15, e));
			cover = max(cover, smoothstep(1.2, 1.0, e));
		}
		hides = smoke;
	} else if (shape == STARS) {
		float beat = floor(clock * 8.0) + seed;
		float gone = thin * smoothstep(0.25, 1.0, age);
		float there = 1.0 - gather * (1.0 - age);
		for (int i = 0; i < rays; i++) {
			float n = float(i);
			float lot = hash(vec3(n, 4.0, seed));
			if (lot < gone || lot > there) {
				continue;
			}
			vec2 at = vec2(hash(vec3(n, 1.0, seed)), hash(vec3(n, 2.0, seed))) * 2.0 - 1.0;
			at *= sqrt(1.0 - 0.5 * at.yx * at.yx) * (0.95 - globe);      // in a round field
			vec2 d = abs(p - at) * vec2(wide, 1.0);
			float large = mix(0.35, 1.0, pow(hash(vec3(n, 5.0, seed)), 1.4)) * mix(1.0 - twinkle, 1.0, hash(vec3(n, 6.0, beat)));
			float reach = large * (globe > 0.0 ? globe * 1.5 : star * quad.y / max(radius, 0.005));
			float point = max(smoothstep(reach, 0.0, d.x) * smoothstep(reach * 0.14, 0.0, d.y), smoothstep(reach, 0.0, d.y) * smoothstep(reach * 0.14, 0.0, d.x));
			float light_of = smoothstep(reach * 0.42, 0.0, length(d)) + point * 0.8 + 0.12 * smoothstep(reach * 0.8, 0.0, length(d));
			float there_is = smoothstep(0.03, 0.3, light_of);
			if (globe > 0.0) {
				float e = length(d / vec2(0.62, 1.0)) / (globe * large);
				point *= smoothstep(0.55, 0.95, age);
				light_of = max(mix(1.0, 0.1, smoothstep(0.05, 0.95, e)) * step(e, 1.0), point);
				there_is = max(smoothstep(1.0, 0.9, e), smoothstep(0.1, 0.4, point));
			}
			heat = max(heat, light_of);
			cover = max(cover, there_is);
		}
		heat = min(heat, 1.0);
		hides = smoke;
	} else {
		float reach = 0.34 + 0.62 * pow(noise(vec3(way * 5.0, seed)), 1.3) + 0.55 * pow(noise(vec3(way * 11.0, seed + 5.0)), 2.0);      // splinters of many lengths
		float streak = fbm(vec3(way * 8.0, r * 3.2 - clock * 0.5 + seed), 4);
		float f = fbm(vec3(p * 5.0, seed + 9.0), 5);
		float torn = smoothstep(0.35, 1.0, age);
		float grain = mix(f, streak, 0.45);
		cover = smoothstep(0.0, 0.06, min(reach, 1.08) - r + (f - 0.5) * 0.35) * smoothstep(0.0, 0.05, grain - mix(0.22, 0.50, torn) - r * 0.10);
		float shine = smoothstep(0.62, 0.78, noise(vec3(p * 10.0, seed + 3.0)));
		heat = clamp(0.66 - r * 0.42 - age * 0.12 + (grain - 0.5) * 2.4 + shine * 0.22, 0.0, 1.0);
		hides = smoke;
	}
	vec2 rim = abs(UV - 0.5) * 2.0;
	cover *= smoothstep(1.0, 0.88, max(rim.x, rim.y));      // the square itself never shows
	vec3 lit = colour(heat);
	float solid = mix(hides, 1.0, smoothstep(0.1, 0.5, heat));
	vec3 light = lit * cover * mix(1.0, 1.5, smoothstep(0.6, 1.0, heat));

	if (specks > 0.0) {     // of three sizes, each somewhere in its cell of a grid and there for a moment, thickest in the middle
		for (int k = 0; k < 3; k++) {
			vec2 g = p * (8.0 + 7.0 * float(k)) + 3.7 * float(k);
			vec3 cell = vec3(floor(g), seed + 31.0 * float(k));
			cell.z += floor(clock * 7.0 + hash(cell) * 7.0);
			vec2 in_cell = fract(g) - 0.5 - (vec2(hash(cell), hash(cell + 7.0)) - 0.5) * 0.7;
			float size = mix(0.06, 0.34, pow(hash(cell + 13.0), 2.0)) * clamp(1.5 - r, 0.7, 1.4);
			float speckle = smoothstep(size, size * 0.4, length(in_cell)) * step(1.0 - specks * clamp(1.7 - 1.5 * r, 0.0, 1.0) * mix(0.6, 1.4, age), hash(cell + 3.0));
			light = mix(light, speck * 1.4, speckle);
			cover = max(cover, speckle);
			solid = mix(solid, 1.0, speckle);
		}
	}

	// Soft where it goes into the ground, a wall or a body.
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth, SCREEN_UV).r, 1.0);
	float near = smoothstep(0.0, SOFT * max(radius, 0.05), VERTEX.z - behind.z / behind.w);
	ALBEDO = light * near;
	ALPHA = cover * solid * near;
}
