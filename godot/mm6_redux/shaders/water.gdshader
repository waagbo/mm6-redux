shader_type spatial;

// The game's water tile, laid out in world space so sea, shore and open ocean join up,
// with two layers drifting across each other.  It mirrors the sky as a flat pane does, but the
// sun and the party's light glint on its ripples, the bright lines of the tile: on a flat
// pane a low sun is a solid white column.
uniform sampler2D tile : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tile_size = 5.12;
uniform vec2 drift = vec2(0.035, 0.02);
uniform float ripple = 6.0;     // how steep they are, for their brightness
uniform float gloss = 0.1;      // the roughness of a ripple: the smaller, the smaller its glint
varying vec3 world;
varying vec3 slope;             // which way the ripple faces, for light()

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 water(vec2 p) {
	vec2 uv = p / tile_size;
	vec3 a = texture(tile, uv + TIME * drift).rgb;
	vec3 b = texture(tile, uv.yx * 0.71 - TIME * drift * 0.6 + vec2(0.37, 0.11)).rgb;
	return mix(a, b, 0.45);
}

float height(vec2 p) {
	return dot(water(p), vec3(0.333));
}

void fragment() {
	vec2 d = vec2(0.08, 0.0);
	vec2 lie = ripple * vec2(height(world.xz + d.xy) - height(world.xz - d.xy), height(world.xz + d.yx) - height(world.xz - d.yx));
	slope = normalize(NORMAL - (VIEW_MATRIX * vec4(lie.x, 0.0, lie.y, 0.0)).xyz);
	ALBEDO = water(world.xz);
	ROUGHNESS = 0.22;
	SPECULAR = 0.5;
}

void light() {
	DIFFUSE_LIGHT += max(dot(NORMAL, LIGHT), 0.0) * ATTENUATION * LIGHT_COLOR / PI;
	// The renderer's own highlight (GGX), on the ripple in place of the surface.
	vec3 middle = normalize(LIGHT + VIEW);
	float to_light = max(dot(slope, LIGHT), 0.0);
	float to_eye = max(dot(slope, VIEW), 0.0001);
	float facing = max(dot(slope, middle), 0.0);
	float alpha = gloss * gloss;
	float narrow = alpha / (1.0 - facing * facing * (1.0 - alpha * alpha));
	float glint = narrow * narrow / PI * 0.5 / mix(2.0 * to_light * to_eye, to_light + to_eye, alpha);
	float fresnel = mix(0.04, 1.0, pow(1.0 - max(dot(LIGHT, middle), 0.0), 5.0));
	SPECULAR_LIGHT += to_light * glint * fresnel * ATTENUATION * LIGHT_COLOR * SPECULAR_AMOUNT;
}
