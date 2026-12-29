shader_type sky;

// The game's sky bitmap drawn as a flat cloud layer overhead, fading to haze at the horizon,
// and in front of it the viewer's own sun, where its light comes from.
uniform sampler2D clouds : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D next : source_color, filter_linear_mipmap, repeat_enable;    // the picture it turns into,
uniform float turned = 0.0;     // and how far it has
uniform vec3 horizon : source_color = vec3(0.72, 0.82, 0.93);
uniform vec2 drift = vec2(0.003, 0.001);
uniform float tiling = 0.22;
uniform float light = 1.0;      // what the hour leaves of it: less as night falls
uniform float sunshine = 1.0;   // and of the sun, under stars and sunsets too

void sky() {
	vec3 colour = horizon;
	if (EYEDIR.y > 0.0) {
		vec2 uv = EYEDIR.xz / (EYEDIR.y + 0.12) * tiling + TIME * drift;
		vec3 above = mix(texture(clouds, uv).rgb, texture(next, uv).rgb, turned);
		colour = mix(horizon, above, smoothstep(0.02, 0.35, EYEDIR.y));
	}
	// Not in the sky that the sea mirrors: the sun's own light glints there.
	if (LIGHT0_ENABLED && !AT_CUBEMAP_PASS) {
		float off = degrees(distance(EYEDIR, LIGHT0_DIRECTION));
		float glow = 0.5 * exp(-off / 2.5) + 0.12 * exp(-off / 12.0);
		colour += LIGHT0_COLOR * glow * sunshine;
		colour = mix(colour, LIGHT0_COLOR, (1.0 - smoothstep(1.3, 1.6, off)) * sunshine);
	}
	COLOR = colour * light;
}
