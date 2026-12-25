// A baked part holds four pictures of itself: sun from the left, sun from the right, open sky, its own lamp.
// The place the ball is in decides how much of each is seen (instrument_kit.gd feeds these four).
uniform vec3 sun_left = vec3(0.8);
uniform vec3 sun_right = vec3(0.1);
uniform vec3 open_sky = vec3(0.6);
uniform vec3 own_lamp = vec3(0.6);

// Up and the sun as the camera sees them: the glass faces the player, so it mirrors what is behind them.
uniform vec3 up_view = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_view = vec3(0.3, 0.6, 0.7);

vec3 mirror(vec3 n) {
	vec3 r = reflect(vec3(0.0, 0.0, -1.0), n);
	float high = dot(r, up_view);
	vec3 sky = open_sky * mix(0.75, 0.42, clamp(high, 0.0, 1.0));
	vec3 seen = mix(open_sky * 0.10, sky, smoothstep(-0.02, 0.05, high));
	float thin = 0.05 + 0.55 * pow(1.0 - clamp(n.z, 0.0, 1.0), 2.5);
	return seen * thin + (sun_left + sun_right) * 0.9 * pow(max(dot(r, sun_view), 0.0), 160.0);
}

vec3 to_light(vec3 c) {
	return pow(c, vec3(2.2));
}

vec3 to_screen(vec3 c) {
	return pow(c / (1.0 + max(c - 0.6, vec3(0.0)) * 0.7), vec3(1.0 / 2.2));
}

// The four pictures of one spot, laid over each other as the light of the place wants it.
vec4 lit_by(vec4 left, vec3 right, vec3 sky, vec3 lamp_on, float lamp) {
	vec3 c = to_light(left.rgb) * sun_left;
	c += to_light(right) * sun_right;
	c += to_light(sky) * open_sky;
	c += to_light(lamp_on) * own_lamp * lamp;
	return vec4(c, left.a);
}

// `uv` lies in the first quarter of the picture. Not for TEXTURE: without a screen the engine reports an error
// when that one is handed to a function, so a canvas shader reads it in fragment() and calls lit_by.
vec4 lit(sampler2D part, vec2 uv, float lamp) {
	return lit_by(texture(part, uv), texture(part, uv + vec2(0.5, 0.0)).rgb, texture(part, uv + vec2(0.0, 0.5)).rgb,
		texture(part, uv + vec2(0.5, 0.5)).rgb, lamp);
}

// What a white card would throw back here.
vec3 on_white(float lamp) {
	return sun_left * 0.55 + sun_right * 0.55 + open_sky * 0.62 + own_lamp * lamp * 0.22;
}
