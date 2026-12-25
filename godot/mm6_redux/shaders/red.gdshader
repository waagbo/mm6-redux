shader_type canvas_item;
// The world while an Armageddon shakes the ground: in shades of red, as bright as its colours
// are, as the game's red palette (MM6.exe 0x902780, made at 0x47c793) shows it.

void fragment() {
	COLOR = vec4(dot(texture(TEXTURE, UV).rgb, vec3(1.0 / 3.0)), 0.0, 0.0, 1.0);
}
