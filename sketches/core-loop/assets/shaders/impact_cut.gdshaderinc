// Matches ImpactLook.Form. Each cut has a different outline in monochrome.
const int SPARK = 1;
const int ICE = 2;
const int SLAG = 3;
const int SLAM = 4;
const int FRACTURE = 5;
const int SPLINTER = 6;
const int RUBBLE = 7;

instance uniform int form = 0;
instance uniform vec4 accent : source_color = vec4(1.0);

// Struck steel: white hot, then yellow, orange, dark red. A spark keeps its width: only its light and its length change.
vec3 spark_tone(float left, float brightness) {
	vec3 tone = mix(vec3(0.55, 0.05, 0.01), vec3(2.6, 0.85, 0.14), smoothstep(0.0, 0.45, left));
	return mix(tone, mix(vec3(2.4, 1.35, 0.5), vec3(4.6, 4.0, 2.8), brightness), smoothstep(0.5, 0.95, left));
}

vec4 cut_fragment(vec2 p, float t, float variation, float brightness) {
	vec3 ink = vec3(0.016, 0.012, 0.026);
	vec3 rim = accent.rgb * 1.65;
	vec3 core = mix(rim, vec3(2.8, 2.65, 2.3), brightness);
	float edge;
	float facet;
	if (form == SPARK) {
		// A lightning elbow, with a second barb leaning against it.
		float u = (p.y + 1.0) * 0.5;
		float bend = u < 0.43 ? mix(-0.55, 0.39, u / 0.43) : mix(-0.42, 0.60, (u - 0.43) / 0.57);
		edge = abs(p.x - bend) / (0.13 + 0.22 * (1.0 - u));
		edge = min(edge, max(abs(p.x) * 1.45, abs(u - 0.43) * 10.0));
		facet = 1.0 - smoothstep(0.22, 0.80, edge);
	} else if (form == ICE) {
		float width = min((1.0 - p.y) * 0.76, (1.0 + p.y) * 1.43);
		edge = abs(p.x + 0.18 * p.y) / max(0.01, width);
		facet = (p.x > 0.17 * p.y) ? 0.83 : (p.y < -0.22 ? 0.32 : 0.045);
		rim = mix(vec3(0.019, 0.089, 0.18), accent.rgb * vec3(0.10, 0.48, 0.82), variation);
		core = mix(accent.rgb, vec3(1.7, 2.18, 2.64), brightness);
	} else if (form == SLAG) {
		// Tearing teardrops cool to a dark crust from the tip inward.
		edge = length(vec2(p.x / max(0.14, 0.66 - p.y * 0.43), p.y));
		facet = (1.0 - smoothstep(0.15, 0.68, edge)) * (1.0 - t);
		rim = mix(vec3(1.8, 0.21, 0.012), vec3(0.27, 0.039, 0.016), smoothstep(0.35, 0.98, t));
		core *= vec3(1.42, 0.88, 0.33);
	} else if (form == SLAM) {
		// Shattered roadbed: a dark underside, a raw ochre face and a thin hot lip.
		float x = 1.34 * p.x + (variation - 0.5) * 0.57 * p.y;
		float y = 1.06 * p.y + 0.13 * x;
		edge = max(abs(y) + 0.41 * abs(x), abs(x) + 0.28 * y);
		edge = max(edge, 0.39 * x - y * 1.19);
		rim = mix(vec3(0.082, 0.033, 0.031), vec3(0.36, 0.108, 0.025), variation);
		rim *= 0.37 + 0.63 * step(-0.09, x + 0.41 * y);
		core = mix(accent.rgb, vec3(2.45, 1.02, 0.32), brightness);
		facet = 0.16 * step(0.15, y - 0.33 * x) + 0.79 * step(0.54, y + 0.26 * x);
	} else {
		edge = abs(p.x) / max(0.01, min(1.0 - p.y, (1.0 + p.y) * 2.0));
		facet = 1.0 - smoothstep(0.14, 0.70, edge);
	}
	vec3 shard_tone = mix(rim, core, facet);
	return vec4(mix(shard_tone, ink, smoothstep(0.74, 0.97, edge)), 1.0 - smoothstep(0.91, 1.0, edge));
}
