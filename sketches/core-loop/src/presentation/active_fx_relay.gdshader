shader_type spatial;
render_mode unshaded, cull_disabled, skip_vertex_transform, depth_draw_never, shadows_disabled;
const int ARC = 0;
const int FROST = 1;
const int HEAT = 2;
instance uniform vec4 enamel : source_color = vec4(1.0);
instance uniform vec4 focus_ball;
instance uniform vec3 span;
// x: how far the leap has come, y: how far the blow has faded, z: the light the settings allow.
instance uniform vec3 beat;
// x: this leap's course, y: which crackle of it, z: how deep it may flicker.
instance uniform vec3 chance;
instance uniform int style = 0;
varying flat vec3 ball_view;
varying float fade;
varying float across;
varying float along;
varying flat float strand;

float hash(float n) {
    return fract(sin(n * 12.9898) * 43758.5453);
}

// Straight stretches between sharp corners, which is what a spark's way through air looks like.
vec2 corners(float t, float cells, float seed) {
    float x = t * cells;
    float i = floor(x);
    vec2 a = vec2(hash(i + seed * 17.0), hash(i + seed * 17.0 + 71.0));
    float next = floor(i + 1.5);
    vec2 b = vec2(hash(next + seed * 17.0), hash(next + seed * 17.0 + 71.0));
    return mix(a, b, fract(x)) * 2.0 - 1.0;
}

vec2 wander(float t, float seed) {
    vec2 course = corners(t, 6.0, seed) + 0.42 * corners(t, 15.0, seed + 3.0);
    vec2 crackle = 0.36 * corners(t, 27.0, seed + 7.0 + chance.y);
    return (course + crackle) * smoothstep(0.0, 0.12, t) * smoothstep(0.0, 0.08, 1.0 - t);
}

vec3 leap(vec3 path, vec3 u, vec3 v, vec3 up, float gap, float t) {
    if (style == ARC) {
        vec2 off = wander(t, chance.x) * clamp(gap * 0.055, 0.14, 0.62);
        return path * t + u * off.x + v * off.y;
    }
    // Thrown, not grown: a shallow bow, and the jet of fire curls round its own way.
    vec3 at = path * t + up * 4.0 * t * (1.0 - t) * clamp(gap * 0.04, 0.1, 0.5);
    if (style == HEAT) {
        float curl = t * 15.0 - beat.x * 7.0;
        at += (u * sin(curl) + v * cos(curl)) * 0.10 * sin(t * PI);
    }
    return at;
}

void vertex() {
    ball_view = (VIEW_MATRIX * vec4(focus_ball.xyz, 1.0)).xyz;
    vec3 path = mat3(VIEW_MATRIX) * span;
    vec3 origin = MODELVIEW_MATRIX[3].xyz;
    float gap = max(length(path), 0.001);
    vec3 way = path / gap;
    vec3 u = normalize(cross(way, vec3(0.013, 0.027, 1.0)));
    vec3 v = cross(way, u);
    vec3 up = mat3(VIEW_MATRIX)[1];
    float t = VERTEX.x;
    across = VERTEX.y;
    along = t;
    strand = VERTEX.z;
    float leader = 1.0 - step(1.0, beat.x);
    // Struck: full light, one dip, a second stroke through the same channel, and out at once. A real arc does not fade.
    float hit = beat.y;
    float dip = 1.0 - 0.62 * chance.z * smoothstep(0.30, 0.42, hit) * (1.0 - smoothstep(0.42, 0.54, hit));
    float stroke = style == ARC ? dip * step(hit, 0.86) : 1.0 - smoothstep(0.55, 1.0, hit);
    fade = beat.z;
    if (strand < -0.5) {
        // The flares: where it leaves the arm, and where it bites.
        bool bite = strand < -1.5;
        vec2 card = VERTEX.xy;
        float size = bite ? 0.95 * (0.7 + 0.5 * hit) : 0.42;
        VERTEX = origin + (bite ? path : vec3(0.0)) + vec3(card * size, 0.12);
        fade *= bite ? (1.0 - leader) * stroke : max(leader * 0.7, stroke) * (style == ARC ? 1.0 : 1.0 - smoothstep(0.2, 0.6, beat.x));
        along = card.x;
        across = card.y;
    } else {
        float width;
        vec3 here;
        vec3 next;
        if (strand < 0.5) {
            here = leap(path, u, v, up, gap, t);
            next = leap(path, u, v, up, gap, t + 0.012);
            width = style == ARC ? 0.27 : (style == HEAT ? 0.30 : (style == FROST ? 0.20 : 0.17));
        } else {
            float own = chance.x + strand * 5.3;
            float start = 0.08 + 0.76 * hash(own);
            float reach = gap * (0.10 + 0.17 * hash(own + 1.0)) * (style == ARC ? 1.0 : 0.0);
            vec3 out_way = normalize(way + u * (hash(own + 2.0) < 0.5 ? -1.0 : 1.0) * (0.45 + 0.7 * hash(own + 3.0)) + v * (hash(own + 4.0) - 0.5));
            vec2 off = wander(t * 0.8, own + 9.0) * reach * 0.16;
            vec2 ahead = wander((t + 0.05) * 0.8, own + 9.0) * reach * 0.16;
            vec3 root = leap(path, u, v, up, gap, start);
            here = root + out_way * reach * t + u * off.x + v * off.y;
            next = root + out_way * reach * (t + 0.05) + u * ahead.x + v * ahead.y;
            width = 0.13 * (1.0 - 0.8 * t) * step(0.001, reach);
            // A branch starts when the leap has come past it, and dies first.
            fade *= (1.0 - smoothstep(0.35, 0.6, hit)) * step(t, (beat.x - start) * 5.0) * (1.0 - 0.7 * t);
        }
        if (style == ARC) {
            float grown = strand < 0.5 ? step(t, beat.x) : 1.0;
            width *= mix(1.0, 0.45, leader);
            fade *= grown * mix(stroke, 0.75, leader);
        } else {
            float tail = style == HEAT ? 0.55 : (style == FROST ? 0.30 : 0.38);
            float behind = (beat.x + hit * tail - t) / tail;
            fade *= step(0.0, behind) * (1.0 - smoothstep(0.0, 1.0, behind));
            width *= style == HEAT ? 0.35 + 0.9 * smoothstep(0.0, 0.5, behind) : 1.0 - 0.8 * clamp(behind, 0.0, 1.0);
        }
        here += origin;
        next += origin;
        vec3 side = cross(next - here, here);
        VERTEX = here + side / max(length(side), 0.0001) * across * width;
    }
}

void fragment() {
    vec3 offset = ball_view - VIEW * dot(ball_view, VIEW);
    float clear = smoothstep(1.08, 1.75, dot(offset, offset) / (focus_ball.w * focus_ball.w));
    float core;
    float sheath;
    if (strand < -0.5) {
        vec2 p = vec2(along, across);
        float r = length(p);
        float turn = atan(p.y, p.x);
        float rays = pow(abs(corners(turn / TAU + 0.5, 23.0, chance.x + chance.y).x), 3.0);
        core = 1.0 - smoothstep(0.03, 0.17 + 0.30 * rays, r);
        sheath = pow(max(0.0, 1.0 - r), 2.6) * 0.6;
    } else {
        float edge = abs(across);
        core = 1.0 - smoothstep(0.09, 0.25, edge);
        sheath = pow(1.0 - edge, 2.2) * 0.62;
        if (style == HEAT) {
            core = (1.0 - smoothstep(0.10, 0.55, edge)) * 0.8;
        } else if (style != ARC) {
            core = 1.0 - smoothstep(0.25, 0.55, edge);
        }
    }
    // Only lightning burns white. The rest keep the colour that names them.
    ALBEDO = mix(enamel.rgb * 1.25, style == ARC ? vec3(2.6, 2.7, 2.6) : enamel.rgb * 1.5 + vec3(0.35), core);
    ALPHA = clear * fade * smoothstep(1.2, 3.4, -VERTEX.z) * max(core, sheath);
}
