// A mark lying on whatever the camera sees (src/combat/ground_light.gd).
// The box is only a window: each pixel finds the solid surface behind it in the depth buffer and
// lights it if that point is inside the zone seen from above, which is where the blow hurts. So the
// mark takes the shape of slopes, banks, decks and the inside of a pipe, a wall in front of it
// hides it, and there is no coplanar geometry to flicker. The look is ground_paint.gdshaderinc.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_front, shadows_disabled, fog_disabled;
// Not on a machine, a pilot or the ball: they mark their own pixels (src/core/body_pixels.gd).
stencil_mode read, compare_not_equal, 128;

#include "res://assets/shaders/ground_paint.gdshaderinc"

uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 ink : source_color = vec3(0.09, 0.07, 0.07);
uniform vec3 lamp_warm : source_color = vec3(1.0, 0.72, 0.3);
global uniform vec4 horde_sight_ball;
// Up a wall (src/combat/reach.gd): metres above the floor the light reaches, how upright a wall
// is, and metres it is filled.
uniform vec3 climb = vec3(2.0, 0.766, 0.2);

// xyz the zone's origin; w 0 for a disc or slice, 1 for a street.
instance uniform vec4 origin;
// Disc or slice: inner radius, outer radius, middle angle, half angle. A sweep: inner radius, outer
// radius, start angle, signed arc. Street: metres behind the origin, metres ahead, half width,
// heading angle.
instance uniform vec4 extent;
// Lowest and highest metres from the ground plane lit; the moving front (metres or radians); the
// edge width.
instance uniform vec4 band;
// The ground plane through the origin.
instance uniform vec2 slope;
// World height above which no wall or ledge takes the light (reach.gd).
instance uniform float ceiling = 1000000.0;
// World height below which no wall or foot of a cliff takes it.
instance uniform float bottom = -1000000.0;
// The ball's own strike: only the ground its middle stands on, never a wall up or down from it.
instance uniform bool own_ground = false;
// A blow that hurts (ground_paint.gdshaderinc gives it its rim).
instance uniform bool danger = false;
// A boss's big blow (src/boss/big_blow.gd): a second rim inside the first.
instance uniform bool big = false;
instance uniform vec4 tone : source_color;
// Share filled, fill kind, front half width, strength.
instance uniform vec4 fill;
// Ring segments left dark (hazard.gd RING_SEGMENTS), 24 bits to a word.
instance uniform uvec2 open_bits;
// The zone's middle line from the origin (x, z of both ends) and the ground height along it.
instance uniform vec4 middle;
instance uniform vec4 floor_near;
instance uniform vec4 floor_far;
// How that floor leans under a disc whose middle stands on a wall (reach.gd).
instance uniform vec2 lean = vec2(0.0);

// The walked floor under p, and how far to the side of the middle line p lies.
vec2 floor_under(vec2 p) {
	vec2 line = middle.zw - middle.xy;
	float share = clamp(dot(p - middle.xy, line) / max(dot(line, line), 0.0001), 0.0, 1.0);
	float along = share * 7.0;
	int i = min(int(along), 6);
	float a = i < 4 ? floor_near[i] : floor_far[i - 4];
	float b = i + 1 < 4 ? floor_near[i + 1] : floor_far[i - 3];
	return vec2(mix(a, b, along - float(i)) + dot(lean, p - middle.xy), length(p - middle.xy - line * share));
}

// A mark whose whole ground climbs this much (rise per metre, squared; about 31 degrees) lies on a wall.
const float ON_WALL = 0.36;

float wrap_angle(float a) {
	return mod(a + PI, TAU) - PI;
}

void fragment() {
	float depth = textureLod(depth_texture, SCREEN_UV, 0.0).r;
	float deep = depth;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	deep = depth * 2.0 - 1.0;
#endif
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, deep, 1.0);
	vec3 at = (INV_VIEW_MATRIX * vec4(v.xyz / v.w, 1.0)).xyz;
	vec2 p = at.xz - origin.xz;
	int kind = int(fill.y + 0.5);
	bool sweeps = kind == SWEEP || kind == HATCH;

	// Signed distance in metres to the zone's outline, seen from above; negative inside.
	float d;
	float r = length(p);
	float along = 0.0;
	float across = 0.0;
	if (origin.w < 0.5) {
		d = r - extent.y;
		if (extent.x > 0.0) {
			d = max(d, extent.x - r);
		}
		if (!sweeps && extent.w < PI - 0.001) {
			float over = abs(wrap_angle(atan(p.y, p.x) - extent.z)) - extent.w;
			d = max(d, r * sin(clamp(over, -1.5707, 1.5707)));
		}
	} else {
		vec2 h = vec2(cos(extent.w), sin(extent.w));
		along = dot(p, h);
		across = dot(p, vec2(-h.y, h.x));
		d = max(max(-extent.x - along, along - extent.y), abs(across) - extent.z);
	}
	// Derivatives are taken before any discard: a neighbour pixel must still have run them.
	vec3 face = cross(dFdx(at), dFdy(at));
	float px = clamp(fwidth(d), 0.002, 0.6);
	// The height counts for the bars too, the way the whole mark rises: on a cliff they stay about as broad as on the
	// level and do not run down it in long streaks.
	float rise = dot(slope, SLANT);
	vec2 spot = at.xz + SLANT * (abs(rise) > 0.05 ? 0.6 * sign(rise) : 0.0) * (at.y - origin.y);
	vec4 spot_px = vec4(dFdx(spot), dFdy(spot));
	float rise_px = clamp(fwidth(at.y), 0.002, 0.6);

	float height = at.y - origin.y - dot(slope, p);
	if (depth <= 0.0 || height < band.x || height > band.y || d > 0.4) {
		discard;
	}
	vec4 ball = horde_sight_ball;
	// Not on the ball itself: its hull, and what it carries above its middle. The ground under and
	// beside it stays lit, and the glass is drawn over the mark (ball_looks.gd).
	if (ball.w > 0.0) {
		float out_m = distance(at, ball.xyz) / ball.w;
		if ((at.y > ball.y - 0.9 * ball.w && out_m < 1.1) || (at.y > ball.y - 0.2 * ball.w && out_m < 1.5)) {
			discard;
		}
	}
	if ((open_bits.x | open_bits.y) != 0u && origin.w < 0.5) {
		int segment = int(mod(atan(p.y, p.x), TAU) / TAU * 48.0) % 48;
		uint word = segment < 24 ? open_bits.x : open_bits.y;
		if ((word & (1u << uint(segment % 24))) != 0u) {
			discard;
		}
	}
	face = normalize(face);
	if (dot(face, CAMERA_POSITION_WORLD - at) < 0.0) {
		face = -face;
	}
	// A wall takes the light only as high as the blow reaches up it.
	vec2 under = floor_under(p);
	float over = at.y - under.x;
	bool cut = under.x < 90000.0;
	if (face.y < climb.y && (over > climb.x || (cut && over < -climb.x))) {
		discard;
	}
	// A disc on a wall lies on the plane of that wall alone.
	if (dot(lean, lean) > 0.0 && abs(over) > climb.x) {
		discard;
	}
	if (own_ground && (face.y < climb.y || abs(height) > climb.x)) {
		discard;
	}
	// Nor anything above the highest floor the blow walks up to, nor a ledge higher than any bank
	// beside the middle line rolls up to (reach.gd).
	if (over > climb.x && at.y > ceiling) {
		discard;
	}
	float grade = sqrt(1.0 - climb.y * climb.y) / climb.y;
	float bank = climb.x + grade * under.y;
	if (at.y - max(under.x, origin.y) > bank) {
		discard;
	}
	// Nor what lies at the foot of a cliff the zone stands out over.
	if (cut && over < -climb.x && (at.y < bottom || min(under.x, origin.y) - at.y > bank)) {
		discard;
	}
	// Surfaces that face up, to about 83 degrees from level: floors, banks and ridable walls,
	// never the side of a box or a machine.
	float lie = smoothstep(0.08, 0.16, face.y);

	float u = 2.0;
	float span = 1.0;
	if (kind == AREA || kind == GATHER) {
		span = max(extent.y - extent.x, 0.01);
		u = (kind == GATHER ? extent.y - r : r - extent.x) / span;
	} else if (kind == SHOT) {
		span = max(extent.y, 0.01);
		u = (extent.y - r) / span;
	} else if (kind == LANE) {
		span = max(extent.z, 0.01);
		u = abs(across) / span;
	} else if (kind == LAMPLIT) {
		span = max(extent.z, 0.01);
	} else if (kind == SHOVE) {
		span = max(extent.x + extent.y, 0.01);
		u = (along + extent.x) / span;
	}
	float front = 1.0;
	float ahead = 0.0;
	if (kind == RING_FRONT && band.z >= 0.0) {
		front = abs(r - band.z) - fill.z;
	} else if (sweeps) {
		float a = mod((atan(p.y, p.x) - extent.z) * sign(extent.w), TAU);
		ahead = step(max(band.z, 0.0), a) * step(a, abs(extent.w));
		front = r * abs(sin(min(abs(a - max(band.z, 0.0)), 1.5707))) - fill.z;
		d = max(d, r * sin(clamp(a - abs(extent.w), -1.5707, 1.5707)));
	} else if (kind == LAMPLIT) {
		front = band.z;
	}

	float half_m = 0.5 * (extent.y - extent.x);
	if (origin.w > 0.5) {
		half_m = min(extent.z, 0.5 * (extent.x + extent.y));
	} else {
		float half_angle = sweeps ? 0.5 * abs(extent.w) : extent.w;
		if (extent.x <= 0.0) {
			half_m = extent.y;
		}
		if (half_angle < PI - 0.001) {
			// The largest circle that fits into the slice, and towards its point no more than the slice is wide there.
			float s = sin(min(half_angle, 0.5 * PI));
			half_m = min(half_m, min(extent.y * s / (1.0 + s), r * s));
		}
	}
	vec2 light = ground_paint(kind, p, spot, along, across, u, span, fill.x, d, px, front, ahead, band.w, fill.z, danger, spot_px, half_m);
	if (big) {
		light = second_rim(light, d, px, half_m, sweeps ? max(ahead, 1.0 - smoothstep(-px, px, front)) : 1.0);
	}
	float a = max(light.x, light.y);
	// A danger's edge lies inside its dark rim.
	float line_w = max(band.w, 1.6 * px) + (danger ? danger_rim(px, half_m) : 0.0);
	float inky = clamp((light.y - light.x) / max(max(light.x, light.y), 0.001), 0.0, 1.0);
	// Where the camera stands changes nothing: a warning never fades.
	// Above a hand's breadth up a wall: no filling, only the outline and a line where the reach
	// ends, so the wall says "up to here". A travelling ring or spoke still shows where it is.
	// A mark that lies on a wall itself is filled like any other: how full it is says when it strikes.
	if (face.y < climb.y && dot(slope, slope) < ON_WALL && lean == vec2(0.0) && (over > climb.z || (cut && over < -climb.z))) {
		float outline = smoothstep(-line_w - 2.0 * px, -line_w, d);
		if (kind == RING_FRONT || sweeps) {
			outline = max(outline, 1.0 - smoothstep(-px, px, front));
		}
		float lip = max(band.w, 1.6 * rise_px);
		float top = (1.0 - smoothstep(-px, px, d)) * smoothstep(climb.x - lip - rise_px, climb.x - lip, cut ? abs(over) : over) * 0.95;
		a *= outline;
		if (top > a) {
			a = top;
			inky = 0.0;
		}
	}
	vec3 lit = tone.rgb;
	if (kind == LAMPLIT) {
		// The outline keeps the danger's colour; inside it the light is the lamps'.
		lit = mix(lit, lamp_warm, 1.0 - smoothstep(-line_w - 2.0 * px, -line_w, d));
	}
	ALBEDO = mix(lit, ink, inky);
	ALPHA = a * lie * tone.a * fill.w;
}
