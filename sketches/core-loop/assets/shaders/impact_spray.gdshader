shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

#include "res://assets/shaders/impact_cut.gdshaderinc"

instance uniform bool brief = false;
instance uniform float age = 0.0;
instance uniform float power = 1.0;
instance uniform float size = 1.0;
instance uniform float opacity = 1.0;
instance uniform float heat = 1.0;
instance uniform vec4 paint : source_color = vec4(1.0);
// The armour is bare iron: `paint` is the metal itself, and it breaks bright.
instance uniform bool bare = false;
// `paint` is what the struck machine itself wears.
instance uniform bool own_paint = false;
varying flat float family;
varying flat float seed;
varying flat float progress;
varying float light;
varying float gloss;
varying flat float plate_piece;
varying flat float strip;
varying flat float fade;

#include "res://assets/shaders/horde_effects.gdshaderinc"
varying vec3 particle_view;

void vertex() {
	family = float(INSTANCE_ID % 4);
	seed = INSTANCE_CUSTOM.w;
	float chip = 1.0 - step(0.5, family);
	float flare = 1.0 - step(0.5, abs(family - 1.0));
	// Wood and rock throw only pieces of themselves: no sparks, and half as many.
	bool matter = form >= SPLINTER;
	if (matter) {
		chip = family < 0.5 || family > 2.5 ? 1.0 : 0.0;
		flare = 0.0;
	}
	// Whatever strikes steel, a machine also sheds strips. Frost, lightning and heat keep to their own.
	strip = !brief && family > 2.5 && (form == 0 || form == SLAM || form == FRACTURE) ? 1.0 : 0.0;
	chip = max(chip, strip);
	float duration = mix(mix(0.34, 0.68, seed), mix(0.13, 0.24, seed), flare);
	duration = mix(duration, mix(0.51, 0.78, seed), chip);
	progress = clamp(age / duration, 0.0, 1.0);
	float t = min(age, duration);
	vec3 velocity = mat3(MODEL_MATRIX) * INSTANCE_CUSTOM.xyz * power;
	vec3 gravity = vec3(0.0, -32.0, 0.0);
	if (brief) {
		// A quick blow is over in a fifth of a second, so `age` runs faster than the clock here.
		float real = age / 3.6;
		float own = fract(sin(float(INSTANCE_ID) * 12.9898) * 43758.5453);
		progress = clamp(age / (0.36 + 0.42 * seed), 0.0, 1.0);
		float a = float(INSTANCE_ID) * 2.4 + own;
		float pace = (2.2 + 9.0 * own * own) * power;
		if (form == SPARK) {
			// It crawls over the plate: rooted, and at a new angle with every jump.
			// With flashes reduced it stays where it struck.
			a += floor(real * 26.0) * (1.7 + own) * step(0.99, heat);
			pace = 0.01;
		} else if (form == FRACTURE) {
			// The seam lets go to both sides, along one line.
			a = 0.6 + 0.8 * (own - 0.5) + 3.14159 * float(INSTANCE_ID % 2);
			pace *= 1.7;
		}
		velocity = (INV_VIEW_MATRIX[0].xyz * cos(a) + INV_VIEW_MATRIX[1].xyz * sin(a) + INV_VIEW_MATRIX[2].xyz * 0.45 * seed) * pace;
		gravity = form == SPARK ? vec3(0.0) : vec3(0.0, -22.0, 0.0);
		t = real;
	} else if (form == SLAM) {
		velocity.xz *= 1.22;
		velocity.y = max(0.9, velocity.y * 0.54);
	} else if (form == SLAG) {
		gravity.y = -18.0;
		velocity.y += 1.8;
	}
	plate_piece = chip > 0.5 && !brief && strip < 0.5 ? 1.0 : 0.0;
	vec3 pos;
	if (flare > 0.5 && !brief) {
		velocity *= 0.35;
	}
	pos = MODEL_MATRIX[3].xyz + (velocity + gravity * (t * 0.5)) * t;
	vec3 eye = CAMERA_POSITION_WORLD - pos;
	float d = length(eye);
	eye /= max(d, 0.001);
	float end = 1.0 - smoothstep(0.64, 1.0, progress);
	fade = opacity * smoothstep(1.3, 3.6, d) * end;
	vec2 q = VERTEX.xy;
	if (brief && INSTANCE_ID >= (form == SPARK ? 7 : 34)) {
		end = 0.0;
		fade = 0.0;
	}
	if (chip > 0.5 && !brief) {
		float a = seed * 26.0 + t * (13.0 + seed * 9.0);
		float b = seed * 8.0 - t * (7.0 + seed * 6.0);
		vec3 right = vec3(cos(a), 0.0, sin(a));
		vec3 up = vec3(-sin(a) * sin(b), cos(b), cos(a) * sin(b));
		// The scrap lies in x and z, so this order keeps its faces turned outward.
		vec3 n = cross(up, right);
		// Many small scraps and a few large ones: a machine does not break into equal cards.
		float grade = fract(seed * 7.9);
		vec3 plate = vec3(0.13 + 0.42 * grade * grade * grade, 0.10 + 0.10 * seed, 0.09 + 0.26 * grade * grade * seed);
		// One big sheet leads.
		plate *= INSTANCE_ID == 4 ? vec3(0.62, 0.12, 0.44) / plate : vec3(1.0);
		if (form == SPLINTER) {
			plate = vec3(0.09 + 0.10 * grade, 0.12, 0.45 + 0.75 * seed);
		} else if (form == RUBBLE) {
			plate = vec3(0.20 + 0.26 * seed, 0.34 + 0.5 * seed, 0.18 + 0.22 * grade);
		}
		if (strip > 0.5) {
			float roll = 2.2 + 2.4 * fract(seed * 3.7);
			float r = (0.42 + 0.5 * grade) / roll;
			float bend = roll * q.y;
			pos += (right * q.x * (0.08 + 0.07 * seed) + up * sin(bend) * r + n * (1.0 - cos(bend)) * r) * UV2.y * size * end;
			vec3 out_way = n * cos(bend) - up * sin(bend);
			vec3 lamp = normalize(vec3(0.42, 0.78, 0.46));
			light = 0.34 + 0.70 * abs(dot(out_way, lamp));
			gloss = pow(abs(dot(out_way, normalize(lamp + eye))), 24.0);
		} else {
			vec3 q3 = VERTEX * plate * UV2.x;
			pos += (right * q3.x + n * q3.y + up * q3.z) * size * end;
			vec3 face = normalize(right * NORMAL.x / plate.x + n * NORMAL.y / plate.y + up * NORMAL.z / plate.z);
			vec3 sun = normalize(vec3(0.42, 0.78, 0.46));
			light = 0.46 + 0.16 * face.y + 0.66 * max(0.0, dot(face, sun));
			gloss = pow(max(0.0, dot(face, normalize(sun + eye))), 24.0);
		}
	} else {
		vec3 along = normalize(velocity + gravity * t);
		vec3 side = cross(along, eye);
		side /= max(0.001, length(side));
		float width;
		float span;
		if (form == 0 || (!brief && flare < 0.5)) {
			// A spark is a point of hot metal; the eye sees the way it went in a fiftieth of a second.
			float pace = length(velocity + gravity * t) * 0.024;
			width = max(0.030 + 0.030 * seed, d * 0.0030);
			span = clamp(pace * (0.6 + 0.8 * seed), 0.10, 0.75) * (1.0 - 0.6 * progress);
		} else {
			width = mix(0.12 + seed * 0.10, 0.22 + seed * 0.21, flare) * (form == SPARK ? 1.60 : (form == ICE ? 0.80 : 1.0));
			span = mix(0.56 + seed * 1.02, 1.4 + seed * 1.65, flare) * (form == SLAM ? 0.34 : 0.46);
			if (brief) {
				float grade = 0.25 + 0.75 * seed * seed;
				width = form == SPARK ? 0.36 + 0.24 * seed : (form == FRACTURE ? 0.075 : 0.17) * grade;
				span = form == SPARK ? 0.55 + 0.65 * seed : (form == FRACTURE ? 0.95 : (form == ICE ? 0.52 : 0.36)) * grade;
			}
			span *= 1.0 - (form == SPARK ? 0.0 : 0.6) * progress;
		}
		pos += (side * q.x * width + along * (q.y + (form == SPARK && brief ? 0.5 : -0.30)) * span) * size * end * (1.0 - max(UV2.x, UV2.y));
		light = 1.0;
		gloss = 0.0;
	}
	if (matter && chip < 0.5) {
		fade = 0.0;
		pos = MODEL_MATRIX[3].xyz;
	}
	horde_ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	particle_view = (VIEW_MATRIX * vec4(pos, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(particle_view, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec3 col;
	float alpha = fade;
	if (strip > 0.5) {
		// Bright where it was cut, the machine's paint on one side and bare metal on the other.
		vec3 skin = FRONT_FACING && !bare ? paint.rgb * 0.85 : vec3(0.36, 0.34, 0.31);
		float rim = smoothstep(0.55, 0.85, abs(p.x));
		col = mix(skin * light, vec3(0.78, 0.74, 0.67) * light, rim) + vec3(1.0, 0.93, 0.80) * gloss * 0.6;
	} else if (plate_piece > 0.5) {
		if (!FRONT_FACING) { discard; }
		bool torn = UV.x > 0.5;
		if (form >= SPLINTER) {
			// Dull, in the colour of the thing itself, and paler where it broke.
			col = accent.rgb * (0.50 + 0.42 * fract(seed * 13.7)) * light * (torn ? 1.35 : 1.0);
		} else {
			// Plate off a machine: iron or its brown primer, one scrap in five still painted, bright where it tore.
			float kind = fract(seed * 23.1);
			vec3 skin = bare ? paint.rgb * (0.35 + 0.5 * seed) : mix(vec3(0.105, 0.108, 0.112), vec3(0.190, 0.105, 0.065), step(0.45, kind));
			// Off a machine whose paint is known, two scraps in three wear it.
			skin = mix(skin, paint.rgb * 0.75, bare ? 0.0 : (own_paint ? 0.9 * step(0.34, kind) : 0.6 * step(0.80, kind)));
			vec3 raw = vec3(0.42, 0.40, 0.37);
			col = (torn ? raw : skin) * light * 1.55 + vec3(1.0, 0.93, 0.80) * gloss * (torn ? 0.9 : 0.55);
			// Fresh from the blow the tear still glows.
			col += (torn ? 1.0 : 0.0) * vec3(1.9, 0.95, 0.30) * heat * pow(1.0 - progress, 5.0);
		}
	} else if (form != 0 && (brief || family == 1.0)) {
		vec4 cut = cut_fragment(p, progress, seed, heat);
		col = cut.rgb;
		alpha *= cut.a;
	} else {
		// White at the head, straw and then copper behind it, out before it lands.
		float r = abs(p.x);
		float back = clamp(p.y * 0.5 + 0.5, 0.0, 1.0);
		float body = (1.0 - smoothstep(0.15 * (1.0 - back) + 0.05, 0.95 * (1.0 - 0.8 * back), r));
		vec3 straw = form == 0 || bare ? vec3(2.2, 1.2, 0.45) : accent.rgb * 1.7 + vec3(0.2);
		col = mix(mix(straw, vec3(3.6, 3.3, 2.7), heat), straw * vec3(0.75, 0.48, 0.30), clamp(progress * 1.2 + back * 0.5, 0.0, 1.0));
		alpha *= body * (1.0 - back * 0.85);
	}
	ALBEDO = col;
	ALPHA = alpha * horde_coverage(particle_view, horde_ball_view);
}
