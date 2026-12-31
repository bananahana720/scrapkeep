#include "res://assets/shaders/chase_clearance.gdshaderinc"
#include "res://assets/shaders/island_hemp.gdshaderinc"

// Three thick strands laid into one rope from `foot` to `head`, all in the world's own metres.
// VERTEX.y is the way along the rope, UV.x the way round a strand and UV2.x the strand's own angle.
uniform vec3 foot;
uniform vec3 head;
uniform vec3 pluck;
// How far the mountain has carried its upper end from `head`.
uniform vec3 carried;
// One shiver that runs along it: which way and how far it throws the rope, and how far up the rope it is.
uniform vec4 shiver;
// The rope that is to be cut is alive: since when the foremost thick place runs up it, how much of all this is to be seen,
// a clock for its trembling, and 1 where nothing may move. A thick place needs RUN_S from foot to head and one comes every
// `every_s`, so the next is out of the winch before the last goes into the eye. island_rope.gd says the same.
uniform vec4 pull;
uniform float every_s = 1.7;
const float RUN_S = 2.2;
const float LUMP = 0.6;
const float LUMP_M = 10.0;
const float TREMBLE_M = 0.7;
// The other ropes sag this far, most at a third of their length.
uniform vec3 sag;
// Pennants of sailcloth tied along the rope. In such a corner VERTEX.x is the way along the cloth, VERTEX.z the way across
// it, both as shares, and UV2.y is 1.
const float CLOTH_M = 19.0;
const float CLOTH_HALF_M = 4.0;
uniform sampler2D sail : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
// Where it parted, how far the two ends have whipped away, how far the upper one has settled, and how it sways.
uniform float cut_m;
uniform float open : hint_range(0.0, 1.0);
uniform float fall : hint_range(0.0, 1.0);
// How much of the lower end is drawn in, and how far the rope runs on below its foot, down into the cloud.
uniform float wound : hint_range(0.0, 1.0);
uniform float buried;
uniform vec3 aside;
uniform vec3 sway;
// Over a winch the strands draw together and go down through the hole in its lid. How high over the foot the lid is, from
// where on the rope is as thick as ever, from where on it runs straight, and how much of its thickness is left in the
// hole. All 0 where no winch stands. island_rope.gd says the same to the fight.
uniform vec4 neck;
// The loose end that lies along the ground: how thick, the ground under it, how long it is, how far it is out, how high it
// hops and how it trembles. Without a length it is one of the great ropes. Slack from 1 to 0 as it pulls tight: a slack
// rope swings to both sides, and a ball that rolls over it presses it flat.
uniform float girth = 1.0;
uniform float deck[49];
uniform float whole_m = 0.0;
uniform float run_out : hint_range(0.0, 1.0);
uniform float lift;
uniform float tremble;
uniform float slack : hint_range(0.0, 1.0);
uniform float swing;
uniform float clock;
// How much of all of it is seen: a rope that holds thins as one piece. Besides that it gives way to the lens by whole
// lengths, all strands together, so what is seen changes only along it. Where its outside is nearer to the lens than the
// first it is not drawn, and from the second on whole.
uniform vec2 lens = vec2(2.0, 8.0);
uniform float all_seen : hint_range(0.0, 1.0) = 1.0;
// So much is left of a length that hides the ball, and so far beside the line of sight the rope is whole again.
const float BEFORE_BALL = 0.12;
const float BESIDE_M = 5.0;
#ifdef ROPE_MELTS
// This paint draws only what is seen more than the first and no more than the second (island_rope.gd, MELT_STEPS).
uniform vec2 melt_share = vec2(0.0, 1.0);
#endif
uniform sampler2D hemp : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;

const float STRAND = 5.2;
const float ORBIT = 6.0;
const float LAY = 58.0;
const float BAND_EVERY = 26.0;
const float BAND = 4.6;
// One picture of the fibres holds three yarns. So many go round a strand, and one is so long: the yarns are as thick
// against the strand as in a real rope, and run along it.
const float YARNS = 7.0;
const float TILE = 9.0;
// The turns of thin cord in a wrapping, in metres.
const float CORD_M = 0.62;
// From this many metres a pixel on the fibres begin to melt into one tone, and at the second they have.
const vec2 PLAIN_M = vec2(0.10, 0.34);
// How flat a ball presses the slack rope, and how far from the ball it is pressed at all.
const float PRESSED = 0.06;
const float PRESSED_M = 2.6;
const float WHOLE_M = 7.5;
// The lower end lies free of the winch from here on.
const float FREE_FROM_M = 20.0;
const float FREE_M = 60.0;
// At the mountain it draws together to the throat of its iron eye.
const float THROAT = 0.38;
const float THROAT_M = 18.0;
// A torn end closes to a point over so many metres. The three strands are not equally long.
const float POINT_M = 7.0;
const float UNEVEN_M = 1.6;

varying float along;
varying float near_end;
varying float cloth;
// How much of it is seen here.
varying float seen;
varying float half_of_it;
// 1 on the outside of a strand, less than 0 down in the groove to the next one.
varying float outward;

vec3 loose(float s) {
	vec3 level = normalize(vec3(head.x - foot.x, 0.0, head.z - foot.z));
	float link = clamp(s / distance(foot, head), 0.0, 1.0) * 48.0;
	int below = min(int(link), 47);
	float ground = mix(deck[below], deck[below + 1], link - float(below));
	vec3 at = foot + level * s;
	at.y = ground + (ORBIT + STRAND) * girth + lift * (1.0 - exp(-max(s, 0.0) / 30.0));
	float aside_m = tremble * sin(s * 0.16 - clock * 46.0);
	aside_m += swing * (0.7 * sin(s * 0.11 - clock * 7.0) + 0.3 * sin(s * 0.27 + clock * 10.0));
	return at + cross(level, vec3(0.0, 1.0, 0.0)) * aside_m * smoothstep(0.0, 30.0, s);
}

// How much of its height the rope keeps here. Only a ball on the ground presses it, and only while it is slack.
float kept_height(vec3 at) {
	if (horde_sight_ball.w <= 0.0) { return 1.0; }
	float bottom = at.y - (ORBIT + STRAND) * girth - lift;
	float down = 1.0 - smoothstep(1.6, 3.4, (horde_sight_ball.y - bottom) / horde_sight_ball.w);
	float near = 1.0 - smoothstep(PRESSED_M, WHOLE_M, distance(at.xz, horde_sight_ball.xz));
	return mix(1.0, PRESSED, near * down * slack);
}

// So much of the lower end is on the drum, or gone down into the cloud. In the end all of it.
float reeled() {
	return wound * (cut_m + 2.0 + buried);
}

// The rope as it stands between winch and mountain. Under the lid it hangs upright.
vec3 line(float s, vec3 way) {
	// The pull of the mountain fades out downwards: where a ball flies the rope stays where the fight has it.
	float share = max(s / distance(foot, head), 0.0);
	vec3 at = foot + way * s + carried * share * share * share;
	float high = way.y * s;
	if (neck.z <= 0.0 || high >= neck.z) { return at; }
	float span = neck.z - neck.x;
	float t = clamp((high - neck.x) / span, 0.0, 1.0);
	float beside = (3.0 - 2.0 * t) * t * t * neck.z + (t - 1.0) * t * t * span;
	return vec3(foot.x, at.y, foot.z) + vec3(way.x, 0.0, way.z) / way.y * beside;
}

// The thick places at this place on the rope: the foremost, and the next one once it is on its way.
float lumps(float s) {
	float whole = distance(foot, head);
	vec2 since = vec2(pull.x, pull.x - every_s);
	vec2 past = (vec2(s) - whole * mix(since / RUN_S, vec2(0.5), pull.w)) / LUMP_M;
	vec2 there = mix(step(vec2(0.0), since), vec2(1.0, 0.0), pull.w);
	return dot(there, exp(-past * past));
}

// How thick the bundle and one strand of it are here, as a share of the whole. `lies` is the place on the line and `s` the
// place on the rope: they differ while the winch winds.
vec2 thick(float s, float lies, float strand) {
	float bundle = mix(THROAT, 1.0, smoothstep(0.0, THROAT_M, distance(foot, head) - s));
	if (neck.z > 0.0) {
		float high = lies * (head.y - foot.y) / distance(foot, head);
		bundle *= mix(neck.w, 1.0, pow(clamp((high - neck.x) / (neck.y - neck.x), 0.0, 1.0), 2.4));
	}
	if (pull.y > 0.0) {
		bundle *= 1.0 + LUMP * pull.y * lumps(s);
	}
	if (open <= 0.0) { return vec2(bundle); }
	float from_end = abs(s - cut_m) - 1.0;
	float closed = pow(clamp((from_end - strand * UNEVEN_M) / POINT_M, 0.0, 1.0), 0.6);
	return bundle * vec2(mix(0.2, 1.0, smoothstep(0.0, POINT_M + 2.0, from_end)), closed);
}

vec3 middle(float s, bool upper) {
	if (whole_m > 0.0) { return loose(s); }
	float whole = distance(foot, head);
	vec3 way = (head - foot) / whole;
	float h = clamp(s / whole, 0.0, 1.0);
	// The hole holds it.
	float held = neck.z > 0.0 ? smoothstep(neck.x, neck.z, way.y * s) : 1.0;
	vec3 at = line(s, way) + (pluck + sag) * (6.75 * h * (1.0 - h) * (1.0 - h)) * held;
	float past = s - shiver.w;
	at += shiver.xyz * exp(-past * past / 260.0) * cos(past * 0.2) * smoothstep(0.0, 0.05, h) * smoothstep(1.0, 0.8, h) * held;
	if (open <= 0.0) { return at; }
	if (upper) {
		// It springs back up and hangs from the mountain.
		float u = clamp((whole - s) / (whole - cut_m), 0.0, 1.0);
		float left = whole - cut_m;
		vec3 hang = head + carried + vec3(0.0, -0.45, 0.0) * left * u + (sway - aside * 14.0 * (1.0 - fall)) * u * u;
		return mix(at, hang, open);
	}
	// The other end lashes out to the side while the drum, which holds nothing any more, winds it in. Close to the winch it
	// stays on the line it always had, so it never goes through the iron.
	float out_m = s - reeled();
	vec3 lash = normalize(aside + vec3(0.0, 0.45, 0.0) - vec3(way.x, 0.0, way.z) * 0.5);
	return mix(at, mix(line(out_m, way), foot + lash * out_m * 0.85, smoothstep(FREE_FROM_M, FREE_M, out_m)), open);
}

// How much the ball is hidden by a thing so thick at this place: not at all by one that lies beside it or behind it.
float hides_ball(vec3 at, float thick_m, vec3 eye) {
	vec3 sight = horde_sight_ball.xyz - eye;
	vec3 nearest = eye + sight * clamp(dot(at - eye, sight) / max(dot(sight, sight), 0.01), 0.0, 1.0);
	float beside = distance(at, nearest) - thick_m;
	return smoothstep(0.0, horde_sight_ball.w + thick_m, distance(nearest, horde_sight_ball.xyz)) * (1.0 - smoothstep(0.0, BESIDE_M * min(1.0, 3.0 * girth), beside));
}

// How much is seen of a piece that reaches from `a` to `b`.
float seen_of(vec3 a, vec3 b, float thick_m, vec3 eye) {
	vec3 reach = b - a;
	vec3 nearest = a + reach * clamp(dot(eye - a, reach) / max(dot(reach, reach), 0.01), 0.0, 1.0);
	// It thins slowly and then goes at once: a great length of which next to nothing is left would look like glass.
	float near = 1.0 - clamp((distance(eye, nearest) - thick_m - lens.x) / (lens.y - lens.x), 0.0, 1.0);
	float out_of = 1.0 - near * near * near;
	out_of = min(out_of, all_seen);
	// A rope that holds gives way to the ball as a whole.
	if (horde_sight_ball.w <= 0.0 || (open <= 0.0 && whole_m <= 0.0)) { return out_of; }
	float hides = max(hides_ball(a, thick_m, eye), max(hides_ball((a + b) * 0.5, thick_m, eye), hides_ball(b, thick_m, eye)));
	return min(out_of, mix(1.0, BEFORE_BALL, hides));
}

// A taut rope trembles as a whole, in long waves: short ones would crumple its strands.
vec3 trembling(float s, vec3 across, vec3 over) {
	float h = clamp(s / distance(foot, head), 0.0, 1.0);
	vec3 shake = across * sin(s * 0.09 - pull.z * 37.0) + over * 0.6 * sin(s * 0.07 - pull.z * 29.0);
	return shake * TREMBLE_M * pull.y * (1.0 - pull.w) * smoothstep(0.1, 0.25, h) * smoothstep(1.0, 0.85, h);
}

void vertex() {
	cloth = UV2.y;
	float s = VERTEX.y;
	if (whole_m > 0.0) { s *= max(run_out, 0.02) * whole_m / distance(foot, head); }
	bool upper = s > cut_m;
	vec3 at = middle(s, upper);
	vec3 way = normalize(middle(s + 0.5, upper) - middle(s - 0.5, upper));
	vec3 level = normalize(vec3(head.x - foot.x, 0.0, head.z - foot.z));
	vec3 across = normalize(whole_m > 0.0 ? cross(level, vec3(0.0, 1.0, 0.0)) : cross(way, level));
	vec3 over = cross(across, way);
	if (pull.y > 0.0) { at += trembling(s, across, over); }
	seen = seen_of(at, at, (ORBIT + STRAND) * girth, CAMERA_POSITION_WORLD);
	near_end = open > 0.0 ? 1.0 - smoothstep(0.0, 9.0, abs(s - cut_m)) : 0.0;
	if (cloth > 0.5) {
		along = s;
		// Limp it hangs down. On the rope that is to be cut it dips, flips over as the thick place passes and points where the
		// rope pulls. Then it sinks a little until the next one comes.
		vec3 out_from = across * cos(UV2.x) + over * sin(UV2.x);
		float bundle = thick(s, open > 0.0 && !upper ? s - reeled() : s, 0.0).x;
		float u = VERTEX.x;
		float since = mod(pull.x - RUN_S * s / distance(foot, head), every_s);
		float dip = smoothstep(every_s - 0.25, every_s, since) + 1.0 - smoothstep(0.0, 0.1, since);
		float over_it = smoothstep(0.0, 0.2, since) * (1.0 - 0.5 * smoothstep(0.7, every_s - 0.2, since));
		float up = mix(mix(0.0, 1.2, over_it) - 0.9 * dip, 0.9, pull.w);
		vec3 hangs = vec3(0.0, -1.0, 0.0);
		hangs = normalize(hangs + out_from * max(0.0, 0.2 - dot(hangs, out_from)));
		vec3 flies = out_from * cos(up) + way * sin(up);
		vec3 d = normalize(mix(hangs, flies, pull.y));
		vec3 aside_of = cross(way, out_from);
		aside_of = normalize(aside_of - d * dot(aside_of, d));
		vec3 wide = cross(d, aside_of) * 0.87 + aside_of * 0.5;
		vec3 flat_on = cross(d, wide);
		float wave = 0.9 * u * sin(u * 9.0 - pull.z * 16.0 + UV2.x * 3.0) * pull.y * (1.0 - pull.w);
		float half_m = CLOTH_HALF_M * (1.0 - 0.45 * u) * mix(0.6, 1.0, pull.y);
		// Its free end is cut out like a swallow's tail.
		float reach = CLOTH_M * u * (1.0 - 0.22 * (1.0 - abs(VERTEX.z)) * u);
		vec3 knot = at + out_from * (ORBIT + 0.8 * STRAND) * bundle;
		// A pennant goes with the rope it is tied to, and all of it when any of it is in the way.
		seen = min(seen, seen_of(knot, knot + d * CLOTH_M, CLOTH_HALF_M * 0.6, CAMERA_POSITION_WORLD));
		VERTEX = knot + d * reach + wide * VERTEX.z * half_m + flat_on * wave;
		NORMAL = flat_on;
		TANGENT = d;
		BINORMAL = wide;
		half_of_it = UV.y;
		UV = vec2(u * CLOTH_M, UV.y * CLOTH_HALF_M) / 6.0;
	} else {
		float lay = UV2.x + TAU * s / (LAY * girth);
		vec3 out_from = across * cos(lay) + over * sin(lay);
		float turn = UV.x * TAU;
		vec3 round_strand = across * cos(turn) + over * sin(turn);
		float strand = UV2.x / TAU * 3.0;
		float lies = open > 0.0 && !upper ? s - reeled() : s;
		vec2 share = whole_m > 0.0 ? vec2(1.0) : thick(s, lies, strand);
		vec3 off = (out_from * ORBIT * share.x + round_strand * STRAND * share.y) * girth;
		if (whole_m > 0.0) {
			float kept = kept_height(at);
			off.y *= kept;
			at.y -= (ORBIT + STRAND) * girth * (1.0 - kept);
		}
		VERTEX = at + off;
		NORMAL = round_strand;
		outward = dot(out_from, round_strand);
		if (whole_m <= 0.0) {
			vec2 grows = thick(s + 0.5, lies + 0.5, strand) - thick(s - 0.5, lies - 0.5, strand);
			NORMAL = normalize(round_strand - way * (grows.y * STRAND + grows.x * ORBIT * dot(out_from, round_strand)));
		}
		TANGENT = -across * sin(turn) + over * cos(turn);
		BINORMAL = way;
		along = s;
		along /= girth;
		UV = vec2(UV.x * YARNS, along / TILE);
	}
}

void fragment() {
	// The ring of faces that would join the two ends.
	if (open > 0.0 && abs(along - cut_m) < 1.05) { discard; }
	// What the drum has wound in.
	if (open > 0.0 && along < min(cut_m, reeled() - buried)) { discard; }
	// Tight, the loose end opens round the ball it meets, so the ball never vanishes in it and there is rope on both sides.
	if (whole_m > 0.0 && horde_sight_ball.w > 0.0) {
		vec3 here = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		if (distance(here, horde_sight_ball.xyz) < 1.7 * (1.0 - slack) * horde_sight_ball.w) { discard; }
	}
	// The whole rope leaves out what is thinned, and a second paint over it draws nothing else, blended.
	if (!IN_SHADOW_PASS) {
#ifdef ROPE_MELTS
		if (seen >= 0.999 || seen <= max(melt_share.x, 0.004) || seen > melt_share.y) { discard; }
		ALPHA = seen;
#else
		if (seen < 0.999) { discard; }
#endif
	}
#ifdef ROPE_DEPTH
	ALPHA = 0.0;
#else
	if (cloth > 0.5) {
		// One half is tarred: dark before the sky, and the other light before the rock.
		ALBEDO = texture(sail, UV).rgb * mix(vec3(1.55, 1.48, 1.32), vec3(0.13, 0.10, 0.08), smoothstep(-0.06, 0.06, half_of_it));
		ROUGHNESS = 0.9;
		SPECULAR = 0.2;
		if (dot(NORMAL, VIEW) < 0.0) { NORMAL = -NORMAL; }
		NORMAL_MAP = vec3(0.5, 0.5, 1.0);
	} else {
		float pixel_m = fwidth(along);
		float melts = smoothstep(PLAIN_M.x, PLAIN_M.y, pixel_m);
		vec3 plain = textureLod(hemp, UV, 9.0).rgb;
		vec3 fibre = mix(texture(hemp, UV).rgb, plain, 0.35 + 0.45 * melts);
		// A wrapping: thin cord wound close round the whole rope. It has a straight edge, and its turns lie side by side.
		float from_band = abs(mod(along, BAND_EVERY) - BAND_EVERY * 0.5) - BAND * 0.5;
		float wrapped = (1.0 - smoothstep(-pixel_m, pixel_m, from_band)) * (1.0 - near_end);
		float turn = fract(along / CORD_M) - 0.5;
		float cords = 1.0 - smoothstep(0.25, 0.5, pixel_m / CORD_M);
		float round_cord = mix(0.72, sqrt(max(1.0 - 3.4 * turn * turn, 0.0)), cords);
		vec3 cord = island_hemp(plain, 0.42) * mix(0.45, 1.1, round_cord);
		// The rope beside it lies in its shade.
		float shade = 1.0 - 0.45 * exp(-max(from_band, 0.0) / 0.35) * (1.0 - near_end);
		float groove = mix(0.22, 1.0, smoothstep(-0.75, 0.2, outward));
		ALBEDO = mix(island_hemp(fibre, 0.0) * shade, cord, wrapped) * groove;
		ROUGHNESS = mix(texture(grain, UV).r, 0.8, wrapped);
		SPECULAR = 0.3 * groove;
		vec3 laid = mix(texture(relief, UV).rgb, vec3(0.5, 0.5, 1.0), melts);
		NORMAL_MAP = mix(laid, vec3(0.5, 0.5 + 0.8 * turn * cords, 1.0), wrapped);
		NORMAL_MAP_DEPTH = 1.0;
	}
#endif
}
