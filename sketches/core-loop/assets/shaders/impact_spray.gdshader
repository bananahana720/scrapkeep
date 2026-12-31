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
varying flat float family;
varying flat float seed;
varying flat float progress;
varying flat float light;
// A sheet of steel folds along one sharp line: the far side of the fold has a light of its own.
varying flat float light_b;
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
	// Frost, lightning and slag keep their own cuts. Whatever else strikes, a machine sheds sheet, strips and sparks.
	bool steel = !brief && (form == 0 || form == SLAM || form == FRACTURE);
	bool spark = steel && (family > 1.5 || form == 0);
	strip = steel && family > 2.5 ? 1.0 : 0.0;
	chip = max(chip, strip);
	if (matter) {
		chip = family < 0.5 || family > 2.5 ? 1.0 : 0.0;
		flare = 0.0;
	}
	float duration = mix(mix(0.34, 0.68, seed), mix(0.13, 0.24, seed), flare);
	duration = mix(duration, mix(0.51, 0.78, seed), chip);
	progress = clamp(age / duration, 0.0, 1.0);
	float t = min(age, duration);
	vec3 leaves = INSTANCE_CUSTOM.xyz;
	if (spark && chip < 0.5) {
		// Sparks go the way the ball scraped, in a flat fan. A few fly far, most die near the blow.
		leaves = vec3(leaves.x * 0.8, leaves.y * 0.55, leaves.z - 7.0) * (0.55 + 1.1 * seed * seed);
	}
	vec3 velocity = mat3(MODEL_MATRIX) * leaves * power;
	vec3 gravity = vec3(0.0, -32.0, 0.0);
	if (brief) {
		// Fast procs unfurl at the contact, clear the plate, and expire before the next beat.
		vec2 ray = vec2(cos(float(INSTANCE_ID) * 2.4), sin(float(INSTANCE_ID) * 2.4));
		if (form == FRACTURE) {
			float a = float(INSTANCE_ID % 4) * 1.570796 + 0.55 + 0.21 * seed;
			ray = vec2(cos(a), sin(a));
		}
		progress = clamp(age / (0.42 + 0.35 * seed), 0.0, 1.0);
		t = progress * (2.0 - progress);
		velocity = (INV_VIEW_MATRIX[0].xyz * ray.x + INV_VIEW_MATRIX[1].xyz * ray.y) * (1.35 + 2.0 * seed) * power;
		gravity = vec3(0.0);
	} else if (form == SLAM) {
		velocity.xz *= 1.22;
		velocity.y = max(0.9, velocity.y * 0.54);
	} else if (form == SLAG) {
		gravity.y = -18.0;
		velocity.y += 1.8;
	}
	vec3 pos;
	if (flare > 0.5 && !brief && !spark) {
		velocity *= 0.35;
	}
	pos = MODEL_MATRIX[3].xyz + (velocity + gravity * (t * 0.5)) * t;
	vec3 eye = CAMERA_POSITION_WORLD - pos;
	float d = length(eye);
	eye /= max(d, 0.001);
	float end = 1.0 - smoothstep(0.64, 1.0, progress);
	fade = opacity * smoothstep(1.3, 3.6, d) * end;
	vec2 q = VERTEX.xy;
	if (brief && INSTANCE_ID >= (form == FRACTURE ? 8 : 11)) {
		end = 0.0;
		fade = 0.0;
	}
	if (chip > 0.5 && !brief) {
		float a = seed * 26.0 + t * (13.0 + seed * 9.0);
		float b = seed * 8.0 - t * (7.0 + seed * 6.0);
		vec3 right = vec3(cos(a), 0.0, sin(a));
		vec3 up = vec3(-sin(a) * sin(b), cos(b), cos(a) * sin(b));
		vec3 n = cross(right, up);
		light = abs(dot(n, normalize(eye + vec3(0.5, 0.85, -0.25))));
		vec2 plate = vec2(0.44 + 0.30 * seed, 0.28 + 0.22 * fract(seed * 7.9));
		if (form == SPLINTER) {
			plate = vec2(0.09 + 0.10 * fract(seed * 7.9), 0.45 + 0.75 * seed);
		} else if (form == RUBBLE) {
			plate = vec2(0.20 + 0.26 * seed, 0.18 + 0.22 * fract(seed * 7.9));
		}
		light_b = light;
		vec3 bent = vec3(0.0);
		if (strip > 0.5) {
			// Torn off along its length, it rolls up.
			plate = vec2(0.13 + 0.09 * seed, 0.62 + 0.5 * fract(seed * 7.9));
			float roll = (2.2 + 2.4 * fract(seed * 3.7)) * q.y;
			float r = plate.y / max(0.01, 2.2 + 2.4 * fract(seed * 3.7));
			bent = right * q.x * plate.x + up * sin(roll) * r + n * (1.0 - cos(roll)) * r;
		} else {
			// One large sheet, a few middling ones and crumbs. All alike is what looks made up.
			plate *= matter ? 1.0 : (INSTANCE_ID < 4 ? 1.9 : 0.55 + 0.75 * seed * seed);
			float fold = matter ? 0.0 : 0.45 + 0.5 * fract(seed * 5.3);
			vec3 side = right * cos(fold);
			bent = side * q.x * plate.x + up * q.y * plate.y - n * abs(q.x) * plate.x * sin(fold);
			vec3 sun = normalize(eye + vec3(0.5, 0.85, -0.25));
			light = abs(dot(normalize(n * cos(fold) + right * sin(fold)), sun));
			light_b = abs(dot(normalize(n * cos(fold) - right * sin(fold)), sun));
		}
		pos += bent * size * end;
	} else {
		vec3 along = normalize(velocity + gravity * t);
		vec3 side = cross(along, eye);
		side /= max(0.001, length(side));
		float width = mix(0.12 + seed * 0.10, 0.22 + seed * 0.21, flare);
		float span = mix(0.56 + seed * 1.02, 1.4 + seed * 1.65, flare);
		if (spark) {
			width = 0.045 + 0.03 * seed;
			span = 0.35 + 1.25 * seed * seed;
		} else if (form != 0) {
			// Only the leading rays carry the large signature cut. Leave air for the casing.
			if (flare > 0.5) {
				width *= form == SPARK ? 1.60 : (form == ICE ? 1.35 : 1.15);
				span *= form == SLAM ? 0.34 : 0.46;
			} else {
				width *= 0.78;
				span *= 0.6;
			}
			if (brief) {
				width = (0.30 + seed * 0.14) * (form == SPARK ? 1.3 : 1.0);
				span = (0.68 + seed * 0.55) * (form == FRACTURE ? 1.28 : 1.0);
			}
		} else {
			span *= flare > 0.5 ? 0.46 : 0.7;
		}
		span *= 1.0 - 0.72 * progress;
		pos += (side * q.x * width + along * (q.y - 0.30) * span) * size * end;
		light = 1.0;
		light_b = 1.0;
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
	vec3 hot = mix(vec3(0.45, 1.85, 2.95), vec3(4.8, 5.2, 5.6), heat);
	if (bare) { hot = mix(vec3(1.6, 1.1, 0.6), vec3(4.8, 4.2, 3.4), heat); }
	vec3 col;
	float alpha = fade;
	if (form >= SPLINTER) {
		// Dull, in the colour of the thing itself. A splinter breaks off slanted at both ends, a stone has cut corners.
		float edge = form == SPLINTER
			? max(abs(p.x), abs(p.y) + 0.22 * abs(p.x + 0.5 - seed) + 0.10 * sin(p.x * 9.0 + seed * 20.0))
			: max(max(abs(p.x), abs(p.y)), max(0.72 * p.x - 0.70 * p.y, dot(p, vec2(-0.74, 0.62))));
		if (edge > 0.96) { discard; }
		float grain = form == SPLINTER ? step(0.62, fract(p.x * 1.7 + seed * 5.0)) : step(0.25, p.x * 0.5 + p.y);
		col = accent.rgb * (0.50 + 0.42 * fract(seed * 13.7)) * (0.62 + 0.5 * light) * (1.0 - 0.24 * grain);
		col = mix(col, accent.rgb * 0.16, step(form == SPLINTER ? 0.80 : 0.86, edge));
	} else if (form != 0 && (brief || family == 1.0)) {
		vec4 cut = cut_fragment(p, progress, seed, heat);
		col = cut.rgb;
		alpha *= cut.a;
	} else if (strip > 0.5) {
		// Bright where it was cut, the paint of the machine on the other side.
		float rim = smoothstep(0.55, 0.8, abs(p.x));
		vec3 skin = FRONT_FACING ? mix(vec3(0.10, 0.10, 0.11), paint.rgb, 0.7) : vec3(0.42, 0.40, 0.37);
		col = mix(skin * (0.45 + 0.8 * light), vec3(0.92, 0.88, 0.80), rim * 0.7);
	} else if (family < 0.5) {
		float edge = max(max(abs(p.x), abs(p.y)), max(0.65 * p.x - 0.64 * p.y, dot(p, vec2(-0.79, 0.68))));
		if (edge > 0.98) { discard; }
		// Curved glossy armor shard with crisp specular bevel and glowing sheared edge.
		bool cold = form == ICE || form == SPARK;
		float lit = p.x < 0.0 ? light : light_b;
		vec3 enamel = cold ? mix(vec3(0.055, 0.088, 0.165), paint.rgb, 0.18 + 0.34 * seed) : mix(vec3(0.12, 0.115, 0.11), paint.rgb, 0.45 + 0.4 * seed);
		float sheen = pow(lit, 5.5);
		col = cold ? enamel * (0.46 + lit * 1.65) + vec3(0.85, 0.98, 1.25) * 1.60 * sheen : enamel * (0.35 + lit) + vec3(0.22, 0.21, 0.19) * sheen;
		if (bare) { col = paint.rgb * (0.4 + 0.4 * seed) * (0.4 + light) + vec3(0.09, 0.08, 0.07) * sheen; }
		col = mix(col, vec3(0.014, 0.018, 0.036), step(0.82, edge));
		float cut = step(0.60 + 0.16 * p.x, p.y);
		vec3 torn = bare ? vec3(1.15, 1.02, 0.86) : (cold ? mix(hot, vec3(0.28, 1.75, 2.95), progress) : vec3(0.95, 0.90, 0.81));
		// Paint cracks off along the fold.
		col = mix(col, torn, max(cut, cold ? 0.0 : (1.0 - smoothstep(0.03, 0.09, abs(p.x))) * 0.8));
		float rivet = distance(p, vec2(-0.47, -0.41));
		col = mix(col, vec3(0.013, 0.018, 0.035), 1.0 - step(0.25, rivet));
		col = mix(col, bare ? torn * 0.6 : vec3(0.72, 0.88, 0.98), 1.0 - step(0.13, rivet));
	} else if (form == 0 || form == SLAM || form == FRACTURE) {
		col = spark_tone(1.0 - progress, heat);
		alpha *= (1.0 - smoothstep(0.5, 1.0, abs(p.x))) * smoothstep(-1.0, 0.2, p.y) * (1.0 - smoothstep(0.85, 1.0, p.y));
	} else {
		float w = max(0.0, min(1.0 - p.y, 3.2 * (p.y + 1.0)));
		float r = abs(p.x) / max(0.01, w);
		float inner = 1.0 - smoothstep(0.08, 0.40, r);
		float tail = smoothstep(-0.98, 0.85, p.y);
		vec3 rim = family > 2.5 ? vec3(0.08, 1.45, 2.65) : vec3(0.35, 1.95, 3.20);
		if (form != 0) { rim = mix(accent.rgb * 1.1, rim, 0.13); }
		col = mix(rim, hot, inner * (1.0 - tail * 0.72));
		col = mix(col, vec3(0.022, 0.018, 0.026), smoothstep(0.49, 0.72, r));
		alpha *= (1.0 - smoothstep(0.65, 0.99, r)) * (1.0 - tail * 0.45);
	}
	ALBEDO = col;
	ALPHA = alpha * horde_coverage(particle_view, horde_ball_view);
}
