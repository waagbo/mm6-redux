shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// High resolution ground (tools/hd_terrain.py, terrain_hd.gd).  A flat grid is lifted to the
// height map; what the ground shows is mixed per pixel from four materials - earth, the
// map's two kinds of ground (grass, volcanic rock or tropical leaves), cobbles - by a map
// read from the game's own ground squares.

uniform sampler2D height_map : filter_nearest, repeat_disable;
uniform sampler2D slope_map : filter_linear_mipmap, repeat_disable;      // rise per metre east and south
uniform sampler2D splat_map : filter_linear_mipmap, repeat_disable;      // layers 1 and 2, cobbles, distance to the water line
uniform sampler2D shade_map : filter_linear_mipmap, repeat_disable;      // sky seen, crest or hollow, shade under trees
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;
uniform sampler2D caustics : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2DArray ground_colour : source_color, filter_linear_mipmap_anisotropic, repeat_enable;   // + relief in alpha
uniform sampler2DArray ground_surface : filter_linear_mipmap_anisotropic, repeat_enable;                // direction, roughness, crevices
uniform sampler2D shore_index : filter_nearest, repeat_disable;          // per map square: 0 land, 255 water, else a shore square
uniform sampler2DArray shore_tiles : filter_linear_mipmap, repeat_disable;      // their outlines: distance to the water line
uniform float shore_kinds = 12.0;
uniform sampler2D shore_wide : filter_linear, repeat_disable;            // r: rounding of the line, g: coarse distance to it
uniform float shore_reach = 1.28;
uniform float shore_shift = 1.28;
uniform float square = 5.12;
uniform vec3 rim_colour : source_color = vec3(0.26, 0.28, 0.28);
uniform vec2 across[4];             // metres one repeat of each material covers
uniform float grows[4];             // 1 for a layer that grows (grass, tropical leaves): it gives way on
                                    // cliffs and at the water and has drier and lusher patches
uniform vec2 origin;
uniform float extent;
uniform float cell;
uniform float slope_size;
uniform float sea;
uniform float shore_range = 4.0;
uniform float relief = 1.0;         // strength of the materials' surface detail
uniform float edge = 0.14;          // width of the band in which two materials interlock

varying vec3 world;

const int EARTH = 0;               // layers 1 and 2 are the map's own kinds of ground
const int COBBLE = 3;
const mat2 TURN = mat2(vec2(0.7986, 0.6018), vec2(-0.6018, 0.7986));     // 37 degrees

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	ivec2 at = ivec2(floor((w.xz - origin) / cell + 0.5));
	VERTEX.y = texelFetch(height_map, at, 0).r;
	world = vec3(w.x, VERTEX.y, w.z);
}

// Metres to the water line, + on land.  The line is the one the game draws in its shore
// squares, exact within `shore_reach` of it, with the corners of the coast's 5 m staircase
// rounded: `shore_wide` holds how far the line is moved for that at each spot, and the
// distance to the game's line for the squares that have no outline of their own.
float water_line(vec2 p, vec2 dx, vec2 dy) {
	vec2 t = (p - origin) / square;
	float kind = texelFetch(shore_index, clamp(ivec2(floor(t)), ivec2(0), textureSize(shore_index, 0) - 1), 0).r * 255.0;
	float layer = clamp(kind - 1.0, 0.0, shore_kinds - 1.0);
	float d = (textureGrad(shore_tiles, vec3(fract(t), layer), dx / square, dy / square).r - 0.5) * 2.0 * shore_reach;
	vec2 wide = (textureLod(shore_wide, (p - origin) / extent, 0.0).rg - 0.5) * 2.0;
	float far = wide.g * shore_reach;
	// A square of land holds no water of the game's and a square of water no land,
	// whatever the coarse distance says right at its border.
	float game = kind < 0.5 ? max(far, 0.02) : (kind > 254.5 ? min(far, -0.02) : d);
	return game + wide.r * shore_shift;
}

// `v` is a distance whose steepness is not everywhere one metre per metre (two fields
// are added to make the water line).  This gives it back in true metres near its zero,
// so the rim and the foam keep their width.
float in_metres(float v, vec2 dx, vec2 dy) {
	float vx = dFdx(v);
	float vy = dFdy(v);
	float det = dx.x * dy.y - dx.y * dy.x;
	vec2 g = vec2(vx * dy.y - vy * dx.y, vy * dx.x - vx * dy.x) / (abs(det) > 1e-9 ? det : 1e-9);
	return v / clamp(length(g), 0.4, 1.6);
}

// One material seen from above.  The same picture every 5 m shows as a pattern from any
// height, so it is read twice, the second time turned and shifted, and the two are mixed
// in patches.  `c`: colour + relief; `s`: direction (x, z), roughness, crevices.
void material(int layer, vec2 p, vec2 dx, vec2 dy, float patch, out vec4 c, out vec4 s) {
	vec2 scale = 1.0 / across[layer];
	c = textureGrad(ground_colour, vec3(p * scale, float(layer)), dx * scale, dy * scale);
	s = textureGrad(ground_surface, vec3(p * scale, float(layer)), dx * scale, dy * scale);
	s.xy = s.xy * 2.0 - 1.0;
	if (layer != COBBLE && patch > 0.001) {
		vec2 q = TURN * p * scale + vec2(0.37, 0.61);
		vec2 qx = TURN * dx * scale;
		vec2 qy = TURN * dy * scale;
		vec4 c2 = textureGrad(ground_colour, vec3(q, float(layer)), qx, qy);
		vec4 s2 = textureGrad(ground_surface, vec3(q, float(layer)), qx, qy);
		s2.xy = (s2.xy * 2.0 - 1.0) * TURN;      // back to map directions
		c = mix(c, c2, patch);
		s = mix(s, s2, patch);
	}
}

void fragment() {
	vec2 p = world.xz;
	vec2 dx = dFdx(p);
	vec2 dy = dFdy(p);
	vec2 at = (p - origin) / extent;
	float depth = sea - world.y;

	if (depth > 3.4) {
		// Deep sea bed: the water over it lets nothing through, so nothing is worked out.
		ALBEDO = vec3(0.01, 0.03, 0.05);
		ROUGHNESS = 1.0;
		SPECULAR = 0.0;
	} else {
		vec4 wide = textureGrad(noise_map, p / 97.0, dx / 97.0, dy / 97.0);
		vec4 mid = textureGrad(noise_map, p / 23.0 + 0.31, dx / 23.0, dy / 23.0);
		vec4 fine = textureGrad(noise_map, p / 5.3 + 0.67, dx / 5.3, dy / 5.3);

		// What lies here.  The outlines of the two kinds of ground are pushed about by up to
		// 1.5 m so the game's square-by-square steps do not show; roads and the shore keep their place.
		vec2 push = (wide.rg - 0.5) * 3.0 + (mid.rg - 0.5) * 2.0 + (fine.rg - 0.5) * 0.8;
		vec4 here = textureGrad(splat_map, at, dx / extent, dy / extent);
		vec4 pushed = textureGrad(splat_map, at + push / extent, dx / extent, dy / extent);
		float shore = (here.a - 0.5) * 2.0 * shore_range;       // metres to the water line, + on land; broad
		float line = water_line(p, dx, dy);                     // the same, exact, close to the line
		line = in_metres(line, dx, dy);
		vec2 slope_at = (at * (slope_size - 1.0) + 0.5) / slope_size;
		vec2 lie = textureGrad(slope_map, slope_at, dx / extent, dy / extent).rg;
		float steep = length(lie);
		vec3 shade = textureGrad(shade_map, at, dx / extent, dy / extent).rgb;

		float cobble = here.b;
		float amount[4];
		amount[1] = pushed.r;
		amount[2] = pushed.g;
		// What grows does not hold on a cliff, nor where the sea washes over it.
		float cliff = smoothstep(0.85, 1.5, steep + (mid.a - 0.5) * 0.5);
		float holds = (1.0 - cliff) * smoothstep(0.1, 0.9, shore + (mid.b - 0.5) * 1.2);
		for (int i = 1; i < 3; i++) {
			if (grows[i] > 0.5) {
				amount[i] *= holds;
			}
		}
		amount[EARTH] = clamp(1.0 - amount[1] - amount[2] - cobble, 0.0, 1.0);
		amount[COBBLE] = cobble;
		float growth = amount[1] * grows[1] + amount[2] * grows[2];

		// Read the materials that are present, and let the one that stands highest win where
		// two meet: grass grows into the cracks of the earth, earth fills the joints of cobbles.
		float patch = smoothstep(0.42, 0.58, wide.b + (mid.b - 0.5) * 0.35);
		vec4 colour[4];
		vec4 surface[4];
		float top = 0.0;
		for (int i = 0; i < 4; i++) {
			colour[i] = vec4(0.0);
			surface[i] = vec4(0.0);
			if (amount[i] > 0.004) {
				material(i, p, dx, dy, patch, colour[i], surface[i]);
				top = max(top, amount[i] + colour[i].a * 0.4);
			}
		}
		vec3 albedo = vec3(0.0);
		vec4 detail = vec4(0.0);
		float total = 0.0;
		for (int i = 0; i < 4; i++) {
			if (amount[i] > 0.004) {
				float share = max(amount[i] + colour[i].a * 0.4 - (top - edge), 0.0);
				vec3 c = colour[i].rgb;
				if (grows[i] > 0.5) {       // drier and lusher patches
					c *= mix(vec3(1.13, 1.05, 0.80), vec3(0.84, 0.97, 0.92), smoothstep(0.3, 0.7, wide.a + (mid.a - 0.5) * 0.4));
				}
				albedo += c * share;
				detail += surface[i] * share;
				total += share;
			}
		}
		albedo /= total;
		detail /= total;

		// A cliff seen from above stretches the picture down its face.  There the earth is
		// read from the side instead, along whichever way the cliff faces.
		if (cliff > 0.01) {
			vec2 face = abs(lie) / max(abs(lie.x) + abs(lie.y), 0.001);
			vec2 scale = 1.0 / across[EARTH];
			vec3 px = vec3(world.zy * scale, float(EARTH));
			vec3 pz = vec3(world.xy * scale, float(EARTH));
			vec2 gx = vec2(dFdx(world.z), dFdx(world.y)) * scale;
			vec2 gy = vec2(dFdy(world.z), dFdy(world.y)) * scale;
			vec2 hx = vec2(dx.x, dFdx(world.y)) * scale;
			vec2 hy = vec2(dy.x, dFdy(world.y)) * scale;
			vec4 c = textureGrad(ground_colour, px, gx, gy) * face.x + textureGrad(ground_colour, pz, hx, hy) * face.y;
			vec4 s = textureGrad(ground_surface, px, gx, gy) * face.x + textureGrad(ground_surface, pz, hx, hy) * face.y;
			float banding = 0.86 + 0.28 * textureLod(noise_map, vec2(world.y / 3.1, dot(p, vec2(0.013, 0.017))), 0.0).b;
			albedo = mix(albedo, c.rgb * banding * 0.92, cliff);
			detail.zw = mix(detail.zw, s.zw, cliff);
			detail.xy *= 1.0 - 0.6 * cliff;
		}

		// The pictures are 1 cm to the texel; a finer grain keeps the ground crisp underfoot.
		float grain = textureGrad(noise_map, p / 1.9 + 0.13, dx / 1.9, dy / 1.9).a
			+ textureGrad(noise_map, p.yx / 0.53 + 0.71, dx.yx / 0.53, dy.yx / 0.53).a - 1.0;
		float under = smoothstep(0.02, -0.08, line);            // 1 where water lies over the ground
		albedo *= 1.0 + grain * mix(0.3, 0.55, growth) * (1.0 - under);

		// Broad variation: a little lighter on crests, darker in hollows, never one flat tone.
		albedo *= mix(0.90, 1.10, shade.g) * mix(0.93, 1.07, mid.a);
		albedo *= 1.0 - 0.42 * shade.b;                         // under trees and beside rocks

		// The shore.  The game edges its land with a blue-grey wet rim where it meets the
		// water, 20 cm wide: the same rim here, in its colour and along the same ragged
		// line.  It belongs to the land: the bed beyond it keeps the colour of the ground.
		float roughness = detail.z;
		float low = step(world.y, sea + 0.35);                  // not up a cliff that stands in the sea
		float edge_at = line + (fine.a - 0.5) * 0.04;
		float rim = smoothstep(-0.10, -0.01, edge_at) * (1.0 - smoothstep(0.17, 0.27, edge_at)) * low;
		float tone = clamp(dot(albedo, vec3(0.3, 0.55, 0.15)) / 0.075, 0.85, 1.25);
		albedo = mix(albedo, rim_colour * tone, rim * 0.95);
		roughness = mix(roughness, 0.35, rim);
		// Under water the light dims with depth and dances on the bed.
		if (under > 0.0) {
			vec2 flow = TIME * vec2(0.021, 0.014);
			float glint = textureGrad(caustics, p / 4.1 + flow, dx / 4.1, dy / 4.1).g
				* textureGrad(caustics, p.yx / 5.7 - flow * 1.3 + 0.4, dx.yx / 5.7, dy.yx / 5.7).g;
			float through = exp(-max(depth, 0.0) / 2.2);
			vec3 sunk = albedo * mix(vec3(0.20, 0.42, 0.50), vec3(1.0), through)
				+ vec3(0.75, 0.95, 0.85) * glint * 2.2 * smoothstep(0.05, 0.45, depth) * through;
			albedo = mix(albedo, sunk, under);
			roughness = mix(roughness, 0.9, under);
		}

		vec2 bump = detail.xy * relief * (1.0 - 0.6 * rim);
		vec3 n = normalize(vec3(-lie.x + bump.x, 1.0, -lie.y + bump.y));
		NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
		ALBEDO = albedo;
		ROUGHNESS = roughness;
		SPECULAR = 0.3;
		AO = shade.r * mix(1.0, detail.w, 0.7);
		AO_LIGHT_AFFECT = 0.25;
	}
}
