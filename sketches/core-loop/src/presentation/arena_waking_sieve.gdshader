shader_type spatial;
render_mode diffuse_burley, cull_disabled;
uniform sampler2D stone : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D surface_normal : hint_normal, repeat_enable;
uniform sampler2D rough : repeat_enable;
uniform vec3 tint : source_color;
uniform float tile;
uniform float metal;
uniform float pitch;
uniform float gauge;
uniform int pattern;
uniform int seam;
uniform vec2 impact;
uniform float strength;
uniform vec2 crown = vec2(100.0);
uniform float bow = 1.78;
// The glow from the drum below. It dies down while a bite is marked, so the mark can be read.
uniform float ember = 1.0;
uniform vec2 brush = vec2(0.0);
// The floor can go: its seams change to this colour, brighter for one beat, and the grid shakes.
uniform vec3 open_colour : source_color = vec3(0.2, 0.8, 0.7);
uniform float open = 0.0;
uniform float beat = 0.0;
uniform float shake = 0.0;
// A cracked plate hangs through where it was struck, and the lit room below shines up through its cracks.
uniform vec3 below : source_color = vec3(0.86, 0.92, 0.95);
uniform float lit = 0.0;
uniform float sag = 0.0;
// The painted rings of the whole deck in the frame of this plate: where, 1 whole or 2 broken, how bright.
uniform vec4 rings[6];
// The dial in the middle of the second floor: how many plates it asks for, how many lie open.
uniform int dial_of = 0;
uniform int dial_done = 0;
uniform vec3 paint : source_color = vec3(0.90, 0.84, 0.66);
varying vec3 pos;
varying vec2 on_deck;

void vertex() {
	pos = VERTEX;
	on_deck = (MODEL_MATRIX * vec4(VERTEX, 0.0)).xz;
	VERTEX.y += bow * (1.0 - smoothstep(1.5, 9.5, distance(pos.xz, crown)));
	VERTEX.y -= sag * (1.0 - smoothstep(1.0, 9.0, distance(pos.xz, impact)));
	VERTEX.y += shake * (0.6 + 0.4 * sin(pos.x * 0.9 + pos.z * 1.3));
}

float line(float d, float width) {
	return 1.0 - smoothstep(width, width + max(0.016, fwidth(d)), d);
}

// Broken plate, not lightning: the cracks run straight and turn at sharp corners.
float zig(float x) {
	return abs(fract(x) - 0.5) * 4.0 - 1.0;
}

// One ring: x how much of its band is here, y its scored edges, z how bright it is. A broken one lies
// in three pieces that have slipped apart, so it differs without colour.
vec3 ring_at(vec2 p, vec4 ring) {
	vec2 d = p - ring.xy;
	float r = length(d);
	if (ring.z < 0.5 || r > 5.0 || r < 2.8) {
		return vec3(0.0);
	}
	float wide = max(0.012, fwidth(r));
	float third = (atan(d.y, d.x) / 6.2831853 + 0.5) * 3.0;
	float whole = 1.0;
	if (ring.z > 1.5) {
		r += 0.42 * (floor(third) - 1.0);
		float along = abs(fract(third) - 0.5) * r * 2.0944;
		whole = 1.0 - smoothstep(0.31 * r * 2.0944 - wide, 0.31 * r * 2.0944 + wide, along);
	}
	float off = abs(r - 3.82);
	float band = 1.0 - smoothstep(0.27 - wide, 0.27 + wide, off);
	float score = line(abs(off - 0.31), 0.045);
	return vec3(band, score, ring.w) * vec3(whole, whole, 1.0);
}

// One field for each plate that has to be open. A done one is painted full, a missing one is an empty
// frame. The same three values as a ring. `deck` is the place on the whole floor, `r` its distance.
vec3 dial_at(vec2 deck, float r) {
	if (dial_of == 0 || r < 4.2 || r > 7.0) {
		return vec3(0.0);
	}
	float wide = max(0.012, fwidth(r));
	float turn = (atan(deck.x, deck.y) / 6.2831853 + 0.5) * float(dial_of);
	float side = (0.5 - abs(fract(turn) - 0.5)) * r * 6.2831853 / float(dial_of) - 0.3;
	float inside = min(side, 1.1 - abs(r - 5.6));
	float done = step(floor(turn), float(dial_done) - 0.5);
	float frame = 1.0 - smoothstep(0.16 - wide, 0.16 + wide, abs(inside - 0.16));
	float full = smoothstep(-wide, wide, inside) * done;
	return vec3(max(frame, full), 1.0 - smoothstep(0.05, 0.05 + wide, abs(inside + 0.05)), 0.15 + 0.6 * done);
}

void fragment() {
	vec2 p = pos.xz;
	vec2 uv = p / tile;
	vec3 albedo = texture(stone, uv).rgb * tint;
	float rad = length(p);
	float spoke = 0.5 * p.y - 0.8660254 * abs(p.x);
	float rim = min(spoke, 30.0 - rad);
	vec2 grid = pattern == 2 ? vec2(p.x, p.y * 0.24) : p;
	if (pattern == 3) {
		grid = vec2(p.x + p.y, p.y - p.x) * 0.7071;
	}
	vec2 cell = abs(fract(grid / pitch) - 0.5) * pitch;
	float web = min(cell.x, cell.y);
	float rib = min(abs(mod(rad + 3.0, 6.0) - 3.0), rim);
	float aperture = min(web - gauge, rib - 0.37);
	float wear = texture(rough, uv).r;
	float dark = smoothstep(-0.08, 0.08, aperture);
	vec2 delta = p - impact;
	float theta = atan(delta.y, delta.x);
	float dist = length(delta);
	float jag = sin(theta * 7.0 + 1.3) * 0.34 + sin(theta * 3.0) * 0.22 + (wear - 0.5) * 0.6;
	// Six cracks run out from the blow. They wander, thin out and never break off.
	float reach = seam == 2 ? 10.0 : (lit > 0.0 ? 9.0 : 7.5);
	float wander = lit > 0.0 ? 0.15 * zig(dist * 0.19 + 0.1) + 0.03 * zig(dist * 0.57 + 0.3) : 0.16 * sin(dist * 1.35 + 0.8) + 0.07 * sin(dist * 3.7) + (wear - 0.5) * 0.1;
	float split = abs(sin(3.0 * (theta + wander) + 0.7)) * dist * 0.33;
	float gap = (seam == 2 ? 0.2 : mix(0.13, 0.34 * (0.6 + 0.8 * wear), lit)) * clamp(1.0 - dist / reach, 0.0, 1.0);
	float fissure = seam > 0 && dist < reach ? line(split, gap) * step(0.012, gap) : 0.0;
	// The ring is a flat course let into the deck: no holes in it. Its paint is worn along the planks.
	vec3 ring = vec3(0.0);
	for (int i = 0; i < 6; i++) {
		ring = max(ring, ring_at(p, rings[i]));
	}
	ring = max(ring, dial_at(on_deck, rad));
	float solid = max(ring.x, ring.y);
	if (aperture > 0.03 && pos.y > -0.05 && solid < 0.5 && fissure * lit < 0.5) { discard; }
	dark *= 1.0 - solid;
	// The torn mesh exposes the crossbars below it. A patch leaves a riveted scar.
	if (seam == 2 && dist < 3.3 + jag && rib > 0.18 && web > 0.075) {
		discard;
	}
	if (seam == 3 && max(abs(delta.x), abs(delta.y)) < 3.1) {
		albedo = mix(vec3(0.09, 0.17, 0.19), vec3(0.5, 0.72, 0.62), wear);
		dark = 0.0;
		fissure = 0.0;
	}
	vec3 iron = vec3(0.16, 0.20, 0.22) * (0.55 + wear);
	albedo = mix(albedo, iron, line(rib, 0.28));
	albedo = mix(albedo, vec3(0.8, 0.39, 0.09), line(abs(rim - 0.46), 0.09));
	albedo *= 1.0 - 0.85 * dark;
	albedo += line(abs(aperture), 0.024) * 0.075;
	// Fresh wood shows along the edge. No glow: a leaf to hit must not wear the colour of danger.
	float splinter = seam > 0 && seam != 3 && dist < reach ? line(split, gap + mix(0.1, 0.3, lit) * clamp(1.0 - dist / reach, 0.0, 1.0)) * (1.0 - fissure) : 0.0;
	// Where light comes through, the torn edge is dark against it. That makes it a gap and not a bolt.
	albedo = mix(albedo, mix(vec3(0.62, 0.50, 0.34), vec3(0.012, 0.014, 0.016), lit), splinter * mix(0.8, 0.95, lit));
	float seams = max(line(rib, 0.16), line(abs(rim - 0.46), 0.14)) * open;
	albedo = mix(albedo, open_colour, seams);
	float scuff = texture(rough, vec2(p.x * 0.9, p.y * 0.07)).r * 0.7 + texture(rough, vec2(p.x * 2.3, p.y * 0.16)).r * 0.3;
	float coat = ring.x * (1.0 - 0.75 * smoothstep(0.52, 0.72, scuff)) * (1.0 - fissure);
	albedo = mix(albedo, paint * (0.8 + 0.3 * wear), coat);
	albedo *= 1.0 - 0.82 * ring.y;
	vec2 blade = p - vec2(0.32, -0.35);
	float shade = 1.0 - smoothstep(0.85, 2.05, length(blade - brush * clamp(dot(blade, brush), 0.0, 27.0)));
	ALBEDO = mix(albedo, vec3(0.018, 0.009, 0.005), fissure) * (1.0 - 0.76 * shade);
	NORMAL_MAP = texture(surface_normal, uv).rgb;
	NORMAL_MAP_DEPTH = 0.86;
	ROUGHNESS = clamp(wear, 0.43, 0.95);
	METALLIC = max(metal, 0.54 * line(rib, 0.29));
	float shine = 1.0 - smoothstep(2.0, 9.0, distance(p, crown));
	// The pieces between the cracks hang at different angles, so each has its own tone.
	float piece = fract(floor((3.0 * (theta + wander) + 0.7) / 3.14159265) * 0.618);
	ALBEDO *= mix(1.0, 0.62 + 0.6 * piece, seam == 1 ? lit * (1.0 - smoothstep(reach * 0.55, reach, dist)) : 0.0);
	// Light only where the plate is open.
	float glow = seam == 1 && dist < reach ? lit * fissure * mix(1.25, 0.45, dist / reach) : 0.0;
	EMISSION = strength * (below * glow + paint * coat * mix(0.12, 0.85, ring.z) + vec3(1.0, 0.33, 0.045) * ember * shine * (0.32 + 0.82 * dark) + vec3(0.18,0.09,0.023) * line(abs(rim - 0.46), 0.09) * (1.0 - open)
			+ open_colour * seams * (0.55 + 0.9 * beat));
}
