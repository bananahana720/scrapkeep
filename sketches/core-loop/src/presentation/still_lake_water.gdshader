shader_type spatial;
render_mode unshaded, cull_back, depth_draw_always;

// Black water a finger deep that mirrors what hangs over it. The mirror is a picture drawn by a second camera under the
// surface, see still_lake.gd. A wave turns the sight line, so the picture breaks where the water moves.
#include "res://assets/shaders/still_lake.gdshaderinc"
#include "res://assets/shaders/world_patch.gdshaderinc"

uniform sampler2D mirror : repeat_disable, filter_linear;
uniform sampler2D bed : hint_depth_texture, repeat_disable, filter_nearest;
uniform float mirror_gain = 5.0;
uniform float shallow_m = 0.10;
// The light of all lamps seen from below, one soft spot each, for sight lines that a wave throws out of the picture.
uniform sampler2D lamp_map : repeat_disable, filter_linear_mipmap;
// The place of that map: its corner and one over its size. And how high the lamps hang.
uniform vec4 lamp_place;
uniform float lamp_high = 8.6;
uniform float roof_gain = 1.6;
// How bright the lamps lie on the waves round the ball, and how much lamplight a wave must meet before it shows them.
uniform float stroke_gain = 0.5;
uniform vec2 stroke_from = vec2(0.05, 0.16);
// How steep the ripples are that cut those strokes up close to the eye.
uniform float ripple = 0.07;

// Metres inside the drawn edge of the water, see still_lake_edge.gd. Outside it the bed lies bare under a wet film.
uniform sampler2D shore_map : repeat_disable, filter_linear, hint_default_white;
uniform vec4 shore_place;
// How much of the bed shows through at the edge and far out, over how many metres it goes, and how much through the film.
uniform vec2 clear = vec2(0.55, 0.05);
uniform float murky_m = 9.0;
uniform float film_clear = 0.42;

varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// The mirror's picture along a sight line, and in w how surely the line lies inside it.
vec4 mirrored(vec3 from, vec3 ray, float reach, mat4 projection) {
	vec4 clip = projection * vec4(from + ray * reach, 1.0);
	vec2 uv = clip.xy / clip.w * 0.5 + 0.5;
	// The last pixel of the picture serves a little beyond its edge, so the mirror does not go dark along the screen's.
	vec2 rim = smoothstep(vec2(-0.12), vec2(-0.01), min(uv, 1.0 - uv));
	uv = clamp(uv, 0.002, 0.998);
	return vec4(textureLod(mirror, vec2(1.0 - uv.x, uv.y), 0.0).rgb, 1.0) * rim.x * rim.y;
}

// Ripples a hand long. Without them a lamp close to the eye lies on the water as a round blob.
vec2 fine_ripple(vec2 at, float pixel) {
	vec2 slope = vec2(0.0);
	float turn = 1.1;
	float size = 0.46;
	for (int i = 0; i < 3; i++) {
		vec2 along = vec2(cos(turn), sin(turn));
		float k = 6.2832 / size;
		slope += along * cos(dot(at, along) * k + clock * sqrt(9.8 * k) * (i == 1 ? -1.0 : 1.0)) * exp(-0.5 * k * k * pixel * pixel * 0.35);
		turn += 2.1;
		size *= 0.72;
	}
	return slope;
}

void fragment() {
	vec2 at = place.xz;
	float pixel = max(length(dFdx(at)), length(dFdy(at)));
	vec3 stirring = lake_stir(at, min(pixel, 1.2));
	vec2 stir = stirring.xy;
	vec3 up = mat3(VIEW_MATRIX) * normalize(vec3(-stir.x, 1.0, -stir.y));
	vec3 flat_up = VIEW_MATRIX[1].xyz;
	float facing = clamp(dot(VIEW, up), 0.0, 1.0);
	// A little stronger than clean water at steep angles, so the sky under the ball does not go out.
	float shine = 0.05 + 0.95 * pow(1.0 - facing, 4.0);

	// The mirrored sight line, folded back below the surface where the second camera's picture lies.
	vec3 ray = reflect(-VIEW, up);
	ray = ray - 2.0 * dot(ray, flat_up) * flat_up;
	float climb = max(-dot(ray, flat_up), 0.03);
	float reach = min(8.5 / climb, 160.0);
	float smear = min(length(stir), 0.5) * smoothstep(0.02, 0.4, pixel) * 0.35;
	vec4 picture = vec4(0.0);
	for (int i = 0; i < 5; i++) {
		picture += 0.2 * mirrored(VERTEX, normalize(ray + flat_up * smear * (float(i) - 2.0) * 0.5), reach, PROJECTION_MATRIX);
	}
	vec3 seen = picture.rgb * mirror_gain;
	float moved = smoothstep(0.01, 0.10, length(stir));
	vec3 glint = vec3(0.0);
	if (moved > 0.0) {
		vec3 sky = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, up), 0.0)).xyz;
		vec2 over = at + sky.xz / max(sky.y, 0.06) * lamp_high;
		vec2 uv = (over - lamp_place.xy) * lamp_place.zw;
		vec2 edge = step(vec2(0.0), uv) * step(uv, vec2(1.0));
		// Sharp for the lamps where the picture does not reach, and soft for their light on the roof: a wave leans
		// into it and shows as a line of its own, even where the picture is all gloom.
		vec3 above = textureLod(lamp_map, uv, 0.6).rgb * (1.0 - picture.a) * shine;
		glint = (above + textureLod(lamp_map, uv, 3.2).rgb * roof_gain * max(shine, 0.2)) * min(length(stir) * 3.0, 1.0) * edge.x * edge.y;
		// Round the ball every side of a wave that leans to a lamp carries it as a long stroke. The mirror alone shows
		// a lamp there no larger than it hangs above, and the waves would be black on black.
		float close = 1.0 - smoothstep(7.0, 20.0, length(VERTEX));
		vec2 cut = stir + fine_ripple(at + stir, pixel) * ripple * close;
		vec3 bent = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, mat3(VIEW_MATRIX) * normalize(vec3(-cut.x, 1.0, -cut.y))), 0.0)).xyz;
		uv = (at + bent.xz / max(bent.y, 0.06) * lamp_high - lamp_place.xy) * lamp_place.zw;
		edge = step(vec2(0.0), uv) * step(uv, vec2(1.0));
		vec3 caught = textureLod(lamp_map, uv, 2.2).rgb;
		glint += caught / max(caught.r, 0.001) * smoothstep(stroke_from.x, stroke_from.y, caught.r) * stroke_gain * max(shine, 0.3) * moved * stirring.z * edge.x * edge.y;
	}

	vec4 under = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, textureLod(bed, SCREEN_UV, 0.0).r, 1.0);
	float deep = (VERTEX.z - under.z / under.w) / max(-normalize(VERTEX).z, 0.05) * dot(VIEW, flat_up);
	// The water itself: a trace of brown and green where one looks into it, a little more under the lamps.
	vec3 lamplight = textureLod(lamp_map, (at - lamp_place.xy) * lamp_place.zw, 4.5).rgb;
	vec3 body = vec3(0.0062, 0.0064, 0.0036) * (0.6 + 1.6 * lamplight.r);
	// The drawn edge, broken up by stones, and it breathes by a hand's width.
	float shore = textureLod(shore_map, (at - shore_place.xy) * shore_place.zw, 0.0).r;
	shore += 1.1 * (world_patch(at / 1.9) - 0.5) + 0.4 * (world_patch(at / 0.45) - 0.5) + 0.05 * sin(clock * 0.8 + at.x * 0.4 + at.y * 0.3);
	float soft = max(fwidth(shore), 0.05);
	float open = smoothstep(-soft, soft, shore);
	// Where it runs out on the shore, or against anything that stands in it, its edge catches the light.
	float edge_m = clamp(fwidth(deep) * 1.3, 0.012, 0.06);
	float broken = 0.65 + 0.35 * sin(at.x * 1.7 + 2.0 * sin(at.y * 0.9));
	float rim = (1.0 - smoothstep(edge_m * 0.4, edge_m, deep)) * broken * open;
	float touch = open * (1.0 - smoothstep(soft, soft + 0.12, shore)) * broken * 0.7;
	rim = max(rim, touch);
	vec3 wet_rim = vec3(0.050, 0.043, 0.034) * (0.5 + 2.0 * lamplight.r);

	// The real bed shows through, and with it the daylight that lies on it. The film keeps only a little of the mirror.
	float through = mix(film_clear, mix(clear.x, clear.y, smoothstep(0.0, murky_m, shore)), open) * (1.0 - shine);
	float mirrors = mix(0.35 * smoothstep(0.45, 0.75, world_patch(at / 1.3)), 1.0, open);
	float covers = 1.0 - through;
	vec3 surface = (body * (1.0 - shine) * open + (seen * shine + glint) * mirrors) / covers;
	// The sheet ends inside the banks but for one low place, where it thins out before its own rim.
	vec2 in_box = at - lamp_place.xy;
	vec2 to_rim = min(in_box, 1.0 / lamp_place.zw - in_box);
	float whole = smoothstep(0.0, 1.5, min(to_rim.x, to_rim.y));
	ALBEDO = mix(surface, wet_rim, rim);
	// The film thins out over the last hand's width while the soaked bank sets in, see still_lake_edge.gdshader. A gap or
	// an overlap would draw a line along the bank's foot.
	float cover_m = mix(0.03, shallow_m * 0.8, open);
	ALPHA = max(smoothstep(0.0, cover_m, deep) * covers, rim * 0.85) * whole;
}
