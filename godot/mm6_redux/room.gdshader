shader_type canvas_item;
// The room of a building in a wide opening: a wide, high resolution still of the room
// (tools/hd_houses.py) with the motion of the game's video laid over its middle.
// Where the video's frame is as its first frame was, the still shows, lit as the frame
// is; where something moves, the video itself shows.  Past the still's ends the room is
// mirrored and goes dark.

uniform sampler2D sheet : filter_linear, repeat_disable;                  // the video's frames
uniform sampler2D still : filter_linear_mipmap, repeat_disable;           // the wide picture
uniform vec2 cell = vec2(1.0);          // one frame, as a share of the sheet
uniform vec2 now = vec2(0.0);           // the corner of the frame that shows, on the sheet
uniform vec2 texel = vec2(0.002);       // one pixel of a frame, as a share of the frame
uniform float room = 460.0;             // how wide the opening is, in pixels of the game's screen
uniform float video = 460.0;            // how wide the video is in them,
uniform float picture = 804.0;          // and the still

vec3 frame(vec2 corner, vec2 at) {
	return texture(sheet, corner + clamp(at, texel * 0.5, vec2(1.0) - texel * 0.5) * cell).rgb;
}

// How much the video differs from its first frame around `at`, 0 to 1.
float change(vec2 at) {
	vec3 d = abs(frame(now, at) - frame(vec2(0.0), at));
	return max(d.r, max(d.g, d.b));
}

void fragment() {
	float x = (UV.x - 0.5) * room;                     // from the middle of the opening
	float reach = abs(x) / (picture * 0.5);            // 1 at the still's end
	float beyond = max(reach - 1.0, 0.0);
	float folded = reach > 1.0 ? max(2.0 - reach, 0.0) : reach;
	vec3 c = texture(still, vec2(0.5 + sign(x) * folded * 0.5, UV.y)).rgb;
	c *= 1.0 - 0.75 * smoothstep(0.0, 0.35, beyond);
	if (abs(x) < video * 0.5) {
		vec2 at = vec2(x / video + 0.5, UV.y);
		vec3 moving = frame(now, at);
		vec3 first = frame(vec2(0.0), at);
		// A little around the point too, so that what moves has no speckled edge.
		float d = max(change(at), 0.5 * (change(at + vec2(texel.x * 1.5, 0.0)) + change(at - vec2(texel.x * 1.5, 0.0))));
		d = max(d, 0.5 * (change(at + vec2(0.0, texel.y * 1.5)) + change(at - vec2(0.0, texel.y * 1.5))));
		float moved = smoothstep(0.10, 0.25, d);
		// Towards the video's sides its light fades out, so that the still has no seam there.
		float inside = smoothstep(0.0, 24.0, video * 0.5 - abs(x));
		c = mix(c + (moving - first) * inside, moving, moved * inside);
	}
	COLOR = vec4(c, 1.0);
}
