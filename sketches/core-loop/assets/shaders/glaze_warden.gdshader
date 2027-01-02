shader_type spatial;
stencil_mode write, compare_always, 128;
// Fired clay under a glaze that is hot or cold. The change runs along the body, tail to head: UV2.x is the resting z.
// COLOR: the glaze's colour, alpha 1 glazed and 0 bare clay. UV: resting x, y. UV2.y: 0 body, 0.25 seam, 0.5 mouth, 1 eye.
render_mode cull_disabled;

uniform sampler2D cells : repeat_enable, filter_linear_mipmap;
uniform sampler2D drift : repeat_enable, filter_linear_mipmap;
// Behind the front it is `now_hot`, ahead of it still `was_hot`.
uniform float front = 99.0;
uniform float was_hot = 0.0;
uniform float now_hot = 0.0;
// 0 the glaze is whole, 1 all of it has come off.
uniform float bare = 0.0;
// It answers a wrong hit in the ball's own colour.
uniform vec3 answer : source_color = vec3(1.0);
uniform float answers = 0.0;
// How far the mouth and the seams are lit by the breath.
uniform float breath = 0.0;
uniform vec3 ember : source_color = vec3(1.0, 0.36, 0.08);
uniform vec3 honey : source_color = vec3(0.84, 0.30, 0.08);
uniform vec3 pale : source_color = vec3(1.0, 0.78, 0.45);
uniform vec3 frost : source_color = vec3(0.80, 0.86, 0.88);

varying vec3 rest;
varying float part;

void vertex() {
	rest = vec3(UV, UV2.x);
	part = UV2.y;
}

// How far a face looks up or out of the body, as it was built.
float facet_up(vec3 at, vec3 facet) {
	vec3 out_of = normalize(vec3(at.x, at.y - 2.6, 0.0) + vec3(1e-4));
	return abs(dot(facet, out_of)) * smoothstep(1.6, 3.6, at.y);
}

vec4 around(sampler2D tex, vec3 p, vec3 w) {
	return texture(tex, p.zy) * w.x + texture(tex, p.xz) * w.y + texture(tex, p.xy) * w.z;
}

void fragment() {
	vec3 facet = normalize(cross(dFdx(rest), dFdy(rest)) + vec3(1e-6));
	vec3 w = pow(abs(facet), vec3(6.0));
	w /= w.x + w.y + w.z;
	float cloud = around(drift, rest * 0.21, w).r;
	float edge = rest.z + (cloud - 0.5) * 1.6;
	float hot = mix(now_hot, was_hot, smoothstep(front - 0.35, front + 0.35, edge));
	float line = (1.0 - smoothstep(0.0, 0.55, abs(edge - front))) * step(front, 40.0);
	float seam = step(0.12, part) * step(part, 0.4);
	float mouth = step(0.4, part) * step(part, 0.75);
	float eye = step(0.75, part);
	float left = smoothstep(bare * 1.3 - 0.12, bare * 1.3, around(drift, rest * 0.55, w).r + 0.02);
	float glaze = COLOR.a * mix(1.0, left, step(0.001, bare));

	// Big cells with smaller ones in them, dark where the glaze has parted.
	float big = around(cells, rest * 0.30, w).r;
	float small = around(cells, rest * 0.83 + 0.37, w).r;
	float wide = 0.02 + fwidth(big) * 1.2;
	float net = 1.0 - smoothstep(0.022, 0.022 + wide, big);
	net = max(net, 0.55 * (1.0 - smoothstep(0.03, 0.05 + fwidth(small), small)));

	vec3 clay = COLOR.a > 0.5 ? vec3(0.42, 0.27, 0.18) : COLOR.rgb;
	clay *= 0.78 + 0.44 * cloud;
	vec3 cold_glaze = mix(COLOR.rgb * 1.25, frost, 0.56) * (0.86 + 0.24 * cloud);
	cold_glaze = mix(cold_glaze, vec3(0.13, 0.09, 0.08), net * 0.75);
	// Hot glaze is wet and deep, and runs down in rivulets.
	float run = texture(drift, vec2(rest.x * 0.55 + rest.z * 0.61, rest.y * 0.13 + TIME * 0.055)).r;
	float thin = fwidth(run);
	float rivulet = smoothstep(0.69 - thin, 0.75 + thin, run);
	// It turns to the orange of heat where it sticks out and stays green in the folds, the four plates stay blue: they are what is hit.
	float plate = step(COLOR.g * 1.5, COLOR.b) * step(COLOR.r, COLOR.g);
	// Mane, muzzle and flue are oxblood and stay so, or hot they cannot be told from the body.
	float oxblood = smoothstep(1.7, 2.3, COLOR.r / max(COLOR.g, 0.01));
	float creep = around(drift, rest * 0.13 + vec3(0.0, TIME * 0.012, 0.0), w).r;
	float honeyed = (1.0 - plate) * (1.0 - oxblood) * smoothstep(0.36, 0.60, creep + 0.22 * facet_up(rest, facet));
	vec3 hot_glaze = mix(COLOR.rgb, honey, honeyed) * (0.75 + 0.5 * cloud);
	vec3 skin = mix(cold_glaze, hot_glaze, hot);
	ALBEDO = mix(clay, skin, glaze);
	ROUGHNESS = mix(0.88, mix(0.42, 0.10, hot), glaze);
	SPECULAR = mix(0.25, 0.6, glaze);
	METALLIC = 0.0;

	vec3 light = honey * honeyed * hot * glaze * (0.34 + 0.30 * breath);
	light += ember * rivulet * hot * glaze * 1.3 * (1.0 - 0.75 * oxblood);
	light += mix(ember, pale, 0.25) * seam * hot * (0.55 + 0.25 * sin(TIME * 2.2 + rest.z) + 0.7 * breath);
	light += mix(ember, pale, cloud) * mouth * (0.10 + 0.55 * hot + 1.3 * breath);
	light += mix(frost * 0.55, pale * 2.2, hot) * eye;
	light += mix(frost, pale, now_hot) * line * 2.4;
	light += answer * answers * glaze * (0.5 + 0.9 * net);
	EMISSION = light * (1.0 - 0.8 * bare);
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
