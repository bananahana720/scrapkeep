// The fine detail of every surface, from two small tiles that the whole game shares (tools/wear_maps.py): what grain it
// has, where it is stained, where its paint lets go, and how it takes the light. Two or three reads for each side a
// pixel faces, no noise worked out per pixel. Mipmaps filter it, so it goes calm with distance and never shimmers.
#ifndef SCRAPKEEP_SURFACE_WEAR
#define SCRAPKEEP_SURFACE_WEAR

global uniform sampler2D wear_fields : filter_linear_mipmap_anisotropic, repeat_enable;
global uniform sampler2D wear_slopes : filter_linear_mipmap_anisotropic, repeat_enable;

// Metres to one tile of what is seen from near and from afar. No whole number of one fits the other.
const float WEAR_NEAR_M = 1.7;
const float WEAR_FAR_M = 9.1;
// wear_maps.py, SLOPE_FULL.
const float WEAR_SLOPE = 1.0;

// Fields are ranked: 0.5 on average, and the share of the surface over 1 - c is c.
struct Wear {
	// x clouds, y grit, z strokes, w flakes.
	vec4 near;
	vec4 far;
	// Slope of the relief in the space of `p`. Add it to the normal.
	vec3 grit;
	vec3 strokes;
	// 1 where the fine detail is drawn, 0 where a pixel is too wide for it.
	float fine;
};

void wear_side(inout Wear s, float w, vec2 at, vec2 dx, vec2 dy, vec3 u, vec3 v) {
	s.near += w * textureGrad(wear_fields, at / WEAR_NEAR_M, dx / WEAR_NEAR_M, dy / WEAR_NEAR_M);
	s.far += w * textureGrad(wear_fields, at / WEAR_FAR_M + 0.37, dx / WEAR_FAR_M, dy / WEAR_FAR_M);
	if (s.fine > 0.0) {
		vec4 tilt = (textureGrad(wear_slopes, at / WEAR_NEAR_M, dx / WEAR_NEAR_M, dy / WEAR_NEAR_M) * 2.0 - 1.0) * WEAR_SLOPE * w;
		s.grit -= u * tilt.x + v * tilt.y;
		s.strokes -= u * tilt.z + v * tilt.w;
	}
}

// Place and normal in metres, in the world or in the model. Strokes run down a wall and along X on a floor.
Wear surface_wear(vec3 p, vec3 n) {
	vec3 dx = dFdx(p);
	vec3 dy = dFdy(p);
	float pixel = max(length(dx), length(dy));
	Wear s = Wear(vec4(0.0), vec4(0.0), vec3(0.0), vec3(0.0), 1.0 - smoothstep(0.008, 0.05, pixel));
	// Most pixels face one way, and read one side only.
	vec3 w = max(pow(abs(n), vec3(6.0)) - 0.02, vec3(0.0));
	w /= w.x + w.y + w.z;
	if (w.x > 0.0) { wear_side(s, w.x, p.yz, dx.yz, dy.yz, vec3(0.0, 1.0, 0.0), vec3(0.0, 0.0, 1.0)); }
	if (w.y > 0.0) { wear_side(s, w.y, p.xz, dx.xz, dy.xz, vec3(1.0, 0.0, 0.0), vec3(0.0, 0.0, 1.0)); }
	if (w.z > 0.0) { wear_side(s, w.z, p.yx, dx.yx, dy.yx, vec3(0.0, 1.0, 0.0), vec3(1.0, 0.0, 0.0)); }
	s.grit *= s.fine;
	s.strokes *= s.fine;
	return s;
}

// 1 on the share `part` of a ranked field, with an edge as soft as a pixel needs.
float wear_share(float field, float part, float soft) {
	return smoothstep(1.0 - part - soft, 1.0 - part + soft, field) * smoothstep(0.0, soft, part);
}

#endif
