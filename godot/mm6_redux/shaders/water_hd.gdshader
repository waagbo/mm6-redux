shader_type spatial;
render_mode blend_mix, cull_back, diffuse_burley, specular_schlick_ggx;

// Water over the high resolution ground.  Where it ends is the water line the game draws in
// its shore squares; how deep it is at each spot comes from the height map: clear over the
// shallows so the bed shows, dark in deep water.  The ripples are the bright lines of the
// game's own water square.

uniform sampler2D height_map : filter_linear, repeat_disable;
uniform sampler2D waves : filter_linear_mipmap_anisotropic, repeat_enable;      // slope east, slope south, height
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable;
uniform sampler2D shore_index : filter_nearest, repeat_disable;          // per map square: 0 land, 255 water, else a shore square
uniform sampler2DArray shore_tiles : filter_linear_mipmap, repeat_disable;      // their outlines: distance to the water line
uniform float shore_kinds = 12.0;
uniform sampler2D shore_wide : filter_linear, repeat_disable;            // r: rounding of the line, g: coarse distance to it
uniform float shore_reach = 1.28;
uniform float shore_shift = 1.28;
uniform float square = 5.12;
uniform vec2 origin;
uniform float extent;
uniform float height_size;
uniform float sea;
uniform vec3 shallow : source_color = vec3(0.16, 0.50, 0.52);
uniform vec3 deep : source_color = vec3(0.035, 0.13, 0.30);
uniform float ripple = 0.55;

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

void fragment() {
	// The place is worked out from the eye, not carried across the sea's one huge sheet:
	// carried, it is too coarse for the water line, which then blurs.
	vec3 here = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 p = here.xz;
	vec2 at = (p - origin) / extent;
	// Beyond the map the sea is deep; the bed's last metres already lie at that depth.
	vec2 inside = clamp(at, 0.0, 1.0);
	float bed = texture(height_map, (inside * (height_size - 1.0) + 0.5) / height_size).r;
	float beyond = length(at - inside) * extent;
	float depth = mix(sea - bed, 6.0, smoothstep(0.0, 6.0, beyond));
	float line = water_line(p, dFdx(p), dFdy(p));
	line = in_metres(line, dFdx(p), dFdy(p));
	line = beyond > 0.01 ? -shore_reach : line;     // not "> 0": inside the map `beyond` is only nearly 0

	vec2 a = texture(waves, p / 6.3 + TIME * vec2(0.034, 0.019)).rg - 0.5;
	vec2 b = texture(waves, p.yx / 9.7 - TIME * vec2(0.023, 0.027) + 0.4).gr - 0.5;
	vec2 c = texture(waves, p / 31.0 + TIME * vec2(-0.011, 0.016)).rg - 0.5;
	float calm = smoothstep(0.0, 1.2, depth);               // ripples die out in the shallows
	float away = length(VERTEX);     // far off, ripples would only glitter
	vec2 lie = (a + b + c * 1.5) * ripple * mix(0.35, 1.0, calm) * mix(1.0, 0.3, smoothstep(50.0, 500.0, away));
	vec3 n = normalize(vec3(lie.x, 1.0, lie.y));

	float deepness = 1.0 - exp(-max(depth, 0.0) / 1.5);
	vec3 colour = mix(shallow, deep, deepness);

	// A thin broken line of foam laps at the water's edge, beside the land's dark rim.
	vec4 grain = texture(noise_map, p / 3.7 + TIME * vec2(0.02, -0.015));
	float lap = 0.5 + 0.5 * sin(TIME * 1.1 + texture(noise_map, p / 41.0).b * 12.0);
	float out_from_land = -line;
	float foam = (1.0 - smoothstep(0.02, mix(0.07, 0.20, lap), out_from_land))
		* smoothstep(0.40, 0.62, grain.a + 0.25 * grain.r) * 0.7;
	colour = mix(colour, vec3(0.93, 0.96, 0.95), foam);

	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = colour;
	ROUGHNESS = mix(0.07, 0.5, foam);
	SPECULAR = 0.55;
	// Water only where the game has water; deep water hides what is under it altogether,
	// so the end of the sea bed never shows.
	float present = smoothstep(-0.005, 0.03, out_from_land) * smoothstep(0.0, 0.02, depth);
	ALPHA = clamp(present * max(mix(0.42, 1.0, smoothstep(0.0, 0.92, deepness)), foam), 0.0, 1.0);
}
