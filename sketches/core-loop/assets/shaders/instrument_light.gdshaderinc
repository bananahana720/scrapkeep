// A baked part holds four pictures of itself: sun from the left, sun from the right, open sky, its own lamp.
// The place the ball is in decides how much of each is seen (instrument_kit.gd feeds these four).
uniform vec3 sun_left = vec3(0.8);
uniform vec3 sun_right = vec3(0.1);
uniform vec3 open_sky = vec3(0.6);
uniform vec3 own_lamp = vec3(0.6);

vec3 to_light(vec3 c) {
	return pow(c, vec3(2.2));
}

vec3 to_screen(vec3 c) {
	return pow(c / (1.0 + max(c - 0.6, vec3(0.0)) * 0.7), vec3(1.0 / 2.2));
}

// `uv` lies in the first quarter of the picture.
vec4 lit(sampler2D part, vec2 uv, float lamp) {
	vec4 a = texture(part, uv);
	vec3 c = to_light(a.rgb) * sun_left;
	c += to_light(texture(part, uv + vec2(0.5, 0.0)).rgb) * sun_right;
	c += to_light(texture(part, uv + vec2(0.0, 0.5)).rgb) * open_sky;
	c += to_light(texture(part, uv + vec2(0.5, 0.5)).rgb) * own_lamp * lamp;
	return vec4(c, a.a);
}

// What a white card would throw back here.
vec3 on_white(float lamp) {
	return sun_left * 0.55 + sun_right * 0.55 + open_sky * 0.62 + own_lamp * lamp * 0.22;
}
