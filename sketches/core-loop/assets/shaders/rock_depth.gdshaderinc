// The depth of World 1's bedded rock (world_rock in world_surface.gdshaderinc, which includes this): soft beds weather
// back under hard ones, blocks part along their joints, and the scan's own height breaks up the rest.

// The deepest a wall goes, in metres. docs/DESIGN.md lets a solid and its drawing part by 0.4 m.
const float ROCK_DEEP = 0.3;

// What a wall is made of near one spot. Places are in the frame of the bedding: along the wall, and down it.
struct DepthSite {
	vec2 from;
	vec2 dx;
	vec2 dy;
	// The bed at `from`, in turns of world_bedding.
	float phase;
	// The joint grid: where `from` lies on it, and the metres from joint to joint.
	float grid;
	float span;
	// The block's own place on the scans.
	vec2 flip;
	vec2 placed;
	// Which way the scans of the soft beds and of the blocks lie here.
	bvec2 turned;
};

float rock_height(float layer, vec2 uv, vec2 dx, vec2 dy, bool turned) {
	if (turned) {
		mat2 turn = mat2(vec2(-0.989, 0.148), vec2(-0.148, -0.989));
		return textureGrad(world_ah, vec3(turn * uv * 0.78 + vec2(0.37, 0.64), layer), turn * dx * 0.78, turn * dy * 0.78).a;
	}
	return textureGrad(world_ah, vec3(uv, layer), dx, dy).a;
}

// Metres below the face of the rock.
float depth_below(vec2 at, DepthSite site) {
	vec2 off = at - site.from;
	float hard = textureLod(world_bedding, vec2(site.phase - off.y / world_beds.x, 0.25), 0.0).a;
	bool block = hard > 0.5;
	float metres = block ? 5.75 : 1.83;
	float scan = rock_height(block ? world_beds.z : world_beds.y, (at * site.flip + site.placed) / metres,
			site.dx * site.flip / metres, site.dy * site.flip / metres, block ? site.turned.y : site.turned.x);
	float below = (block ? 0.22 : 0.10) * (1.0 - smoothstep(0.08, 0.85, scan)) + 0.11 * (1.0 - smoothstep(0.35, 0.65, hard));
	// A joint wanders with the stone and gapes only where the stone beside it has worn.
	float joint = abs(fract(site.grid + (off.x + 0.16 * (scan - 0.5)) / site.span + 0.5) - 0.5) * site.span;
	below = max(below, mix(0.3, 1.0, smoothstep(0.75, 0.25, scan)) * 0.22 * (1.0 - smoothstep(0.01, 0.13, joint)));
	return min(below, ROCK_DEEP);
}

#include "res://assets/shaders/surface_depth.gdshaderinc"

// Takes what world_rock has worked out of this spot. The names and numbers are those of its own lines on beds and joints.
Sunk rock_sink(vec3 q, vec3 dx, vec3 dy, vec3 facet, vec3 w, float breakage, float cut, vec3 eye) {
	float share = depth_share(eye) * depth_upright(facet.y);
	if (share <= 0.0) {
		return Sunk(vec2(0.0), 0.0, vec2(0.0), 1.0, 1.0);
	}
	bool across = w.x > w.z;
	float fault = world_stone(world_beds.z, q + vec3(17.0, 5.2, -3.0), dx, dy, w, 23.0, 1.0 - breakage).ah.a;
	// q.y hangs 0.14 * cut below the bed.
	float bed = 0.14 * cut - q.y;
	float phase = (bed + (fault - 0.5) * 0.32 + 0.09 * (cut - 0.5)) / world_beds.x;
	int index = int(fract(phase) * float(textureSize(world_bedding, 0).x));
	float key = floor(phase) + round(texelFetch(world_bedding, ivec2(index, 1), 0).r * 255.0);
	vec2 span = vec2(4.0) + 7.0 * vec2(world_grain(vec2(key, 3.5)), world_grain(vec2(4.3, key)));
	vec2 grid = (q.xz + vec2(0.23, 0.17) * (fault - 0.5)) / span + vec2(0.27, 0.61) * key;
	vec2 cell = floor(grid) + vec2(key, -key);
	vec3 offset = vec3(world_grain(cell), world_grain(cell.yx + 8.1), world_grain(cell + 3.7));
	DepthSite site;
	site.from = across ? q.zy : q.xy;
	site.dx = across ? dx.zy : dx.xy;
	site.dy = across ? dy.zy : dy.xy;
	site.phase = phase;
	site.grid = across ? grid.y : grid.x;
	site.span = across ? span.y : span.x;
	site.flip = vec2(offset.z > 0.5 ? -1.0 : 1.0, 1.0);
	site.placed = 17.0 * (across ? offset.zy : offset.xy);
	site.turned = bvec2(cut > 0.5, breakage > 0.5);
	return surface_sink(site.from, eye, facet, across ? WORLD_Z : WORLD_X, -WORLD_Y, ROCK_DEEP, share, site);
}
