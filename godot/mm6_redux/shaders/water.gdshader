shader_type spatial;

// The game's water tile, laid out in world space so sea, shore and open ocean join up,
// with two layers drifting across each other.
uniform sampler2D tile : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tile_size = 5.12;
uniform vec2 drift = vec2(0.035, 0.02);
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = world.xz / tile_size;
	vec3 a = texture(tile, uv + TIME * drift).rgb;
	vec3 b = texture(tile, uv.yx * 0.71 - TIME * drift * 0.6 + vec2(0.37, 0.11)).rgb;
	ALBEDO = mix(a, b, 0.45);
	ROUGHNESS = 0.22;
	SPECULAR = 0.5;
}
