shader_type spatial;
// A model turned to stone: the picture in greys, with its dark parts lightened, as the game's
// stone palette (MM6.exe 0x8fc380, made at 0x47c5ef) shows a sprite.  That takes a colour's
// saturation x 0.7034 and its brightness v to (v - 0.8) x 0.8387 + 0.8, and then the average of its
// red, green and blue, all in the picture's own values, not in linear light.

uniform sampler2D picture : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float relief_depth = 0.0;

void fragment() {
	vec3 c = texture(picture, UV).rgb;
	float v = max(max(c.r, c.g), max(c.b, 0.001));
	float grey = ((v - 0.8) * 0.8387 + 0.8) * mix(1.0, (c.r + c.g + c.b) / 3.0 / v, 0.7034);
	ALBEDO = vec3(pow(grey, 2.2));
	ROUGHNESS = 1.0;
	SPECULAR = 0.2;
	NORMAL_MAP = texture(relief, UV).rgb;
	NORMAL_MAP_DEPTH = relief_depth;
}
