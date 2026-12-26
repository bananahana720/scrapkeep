extends RefCounted

const EventKinds := preload("res://src/core/event_kinds.gd")
const Palette := preload("res://src/core/palette.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const LoosePaint := preload("res://src/core/loose_paint.gd")

const SEED := 731
const SCALE := [0.6, 1.2]
const CEILING := 800
const MACHINE_CEILING := 876
const EROSION_ATLAS_PATH := "res://assets/textures/fx/nb3_fx_erosion_atlas.png"
const RADIAL_MASKS_PATH := "res://assets/textures/fx/nb3_fx_radial_masks.png"
const WIND_RIBBON_PATH := "res://assets/textures/fx/nb3_fx_wind_ribbon.png"

# "lens": this light is up to two metres long and comes off machines that stand or arrive right before the lens.
# It thins there as all that flies loose does.
const SPECS := {
	"roll_dust": {"pool": 1, "max": 48, "life": 0.4, "speed": [0.0, 0.0], "spin": 0.0, "spread": 0.0, "gravity": -2.0,
		"size": 0.52, "scale": [0.55, 1.4], "colour": "SANDSTONE", "attach": "ball", "blend": "mix", "shape": "point"},
	"spark_core": {"pool": 4, "max": 24, "life": 0.3, "speed": [8.0, 16.0], "spread": 180.0, "gravity": -12.0,
		"size": Vector3(0.1, 0.1, 0.5), "colour": "row", "attach": "world", "blend": "mix", "shape": "point", "align": true},
	"spark_halo": {"pool": 4, "max": 24, "life": 0.3, "speed": [8.0, 16.0], "spread": 180.0, "gravity": -12.0,
		"size": Vector3(0.18, 0.18, 0.7), "colour": "row", "attach": "world", "blend": "add", "shape": "point", "align": true, "glow": 2.0},
	"crit_core": {"pool": 2, "max": 24, "life": 0.4, "speed": [9.0, 19.0], "spread": 180.0, "gravity": -12.0,
		"size": Vector3(0.17, 0.17, 0.8), "colour": "row", "attach": "world", "blend": "mix", "shape": "point", "align": true},
	"crit_halo": {"pool": 2, "max": 24, "life": 0.4, "speed": [9.0, 19.0], "spread": 180.0, "gravity": -12.0,
		"size": Vector3(0.3, 0.3, 1.1), "colour": "row", "attach": "world", "blend": "add", "shape": "point", "align": true, "glow": 2.5},
	# One pressure ring on the first card, grit on the others. The grit hops less than half a metre.
	"slam_ring": {"pool": 2, "max": 48, "life": 0.42, "speed": [0.8, 2.6], "radial": [4.0, 12.0], "spread": 0.0, "gravity": -9.0,
		"size": 0.2, "colour": "SAND", "attach": "world", "blend": "mix", "shape": "ring", "ring_m": 0.6, "look": "front"},
	"slam_dust": {"pool": 2, "max": 24, "life": 0.8, "speed": [1.2, 3.6], "radial": [1.4, 4.0], "spread": 70.0, "gravity": 0.6, "tail": 0.6,
		"size": 0.55, "colour": "SANDSTONE", "attach": "world", "blend": "mix", "shape": "ring", "ring_m": 1.2},
	"latch_ring": {"pool": 2, "max": 24, "life": 0.2, "speed": [0.0, 0.0], "radial": [-7.0, -6.5], "spread": 0.0, "gravity": 0.0,
		"size": 0.42, "colour": "row", "attach": "world", "blend": "mix", "shape": "ring", "ring_m": 1.2, "glow": 1.5},
	"latch_halo": {"pool": 2, "max": 24, "life": 0.2, "speed": [0.0, 0.0], "radial": [-7.0, -6.5], "spread": 0.0, "gravity": 0.0,
		"size": 0.9, "colour": "row", "attach": "world", "blend": "add", "shape": "ring", "ring_m": 1.2, "glow": 2.0},
	"latch_pulse": {"pool": 2, "max": 16, "life": 0.12, "speed": [9.0, 10.5], "spread": 1.0, "gravity": 0.0, "explosive": 0.6,
		"size": 0.34, "colour": "row", "attach": "world", "blend": "mix", "shape": "point", "forward": true, "glow": 1.8},
	"kill_shards": {"pool": 3, "max": 16, "life": 0.8, "speed": [5.0, 11.0], "spread": 70.0, "gravity": -24.0, "spin": 600.0,
		"size": Vector3(0.3, 0.07, 0.24), "colour": "row", "attach": "world", "blend": "mix", "shape": "point"},
	"crack_debris": {"pool": 2, "max": 32, "life": 1.0, "speed": [4.0, 9.0], "spread": 50.0, "gravity": -24.0,
		"size": Vector3(0.28, 0.2, 0.24), "colour": "CHARCOAL", "attach": "world", "blend": "mix", "shape": "point", "spin": 540.0},
	"cache_ember": {"pool": 2, "max": 24, "life": 1.2, "speed": [1.0, 2.6], "spread": 60.0, "gravity": 0.3,
		"size": 0.62, "colour": "AMBER", "attach": "persist", "blend": "add", "shape": "point", "glow": 1.6, "warm": true, "owner": "vfx"},
	"cache_wisp": {"pool": 2, "max": 8, "life": 2.4, "speed": [0.4, 0.9], "spread": 15.0, "gravity": 0.5, "scale": [1.0, 1.6],
		"size": 0.8, "colour": "CHARCOAL", "attach": "persist", "blend": "mix", "shape": "point", "warm": true, "owner": "vfx"},
	"timber_dust": {"pool": 2, "max": 8, "life": 0.38, "speed": [2.5, 7.0], "spread": 80.0, "gravity": -1.0, "scale": [1.2, 2.6],
		"size": 1.9, "colour": "COPPER", "attach": "world", "blend": "mix", "shape": "ring", "ring_m": 1.6},
	"dig_debris": {"pool": 1, "max": 10, "life": 0.7, "speed": [12.0, 17.0], "spread": 35.0, "gravity": -26.0, "scale": [1.0, 1.8],
		"size": Vector3.ONE * 0.24, "colour": "SANDSTONE", "attach": "world", "blend": "mix", "shape": "point", "owner": "dig"},
	"dig_dust": {"pool": 1, "max": 12, "life": 0.5, "speed": [7.0, 12.0], "spread": 60.0, "gravity": 1.5, "scale": [2.5, 4.0],
		"size": 0.4, "colour": "SANDSTONE", "attach": "world", "blend": "mix", "shape": "point", "owner": "dig"},
	"dig_grit": {"pool": 2, "max": 4, "life": 0.65, "speed": [0.15, 0.4], "spread": 60.0, "gravity": -3.0, "scale": [0.12, 0.25],
		"size": Vector3.ONE * 0.24, "colour": "SANDSTONE", "attach": "persist", "blend": "mix", "shape": "point", "down": true, "owner": "dig"},
	"net_dust": {"pool": 2, "max": 14, "life": 0.6, "speed": [1.5, 3.5], "spread": 80.0, "gravity": 0.8,
		"size": 0.5, "colour": "SANDSTONE", "attach": "world", "blend": "mix", "shape": "ring", "ring_m": 1.0, "owner": "highdraft"},
	"fall_dust": {"pool": 2, "max": 16, "life": 0.75, "speed": [0.2, 1.4], "spread": 75.0, "gravity": -7.0, "scale": [0.5, 1.3], "explosive": 0.7,
		"size": 0.45, "colour": "SANDSTONE", "attach": "world", "blend": "mix", "shape": "ring", "ring_m": 0.7, "down": true, "owner": "heavy"},
	"steam_puff": {"pool": 6, "max": 10, "life": 1.1, "speed": [1.0, 2.6], "spread": 30.0, "gravity": 1.2, "grow": true,
		"size": 0.7, "colour": "LEDGER", "alpha": 0.75, "attach": "world", "blend": "mix", "shape": "point", "owner": "machine"},
	"steam_jet": {"pool": 16, "max": 10, "life": 0.6, "speed": [3.0, 6.0], "spread": 12.0, "gravity": 0.8, "grow": true,
		"size": 0.8, "colour": "LEDGER", "alpha": 0.75, "attach": "persist", "blend": "mix", "shape": "point", "owner": "machine"},
	"brass_spark": {"pool": 6, "max": 16, "life": 0.35, "speed": [6.0, 13.0], "spread": 70.0, "gravity": -16.0,
		"size": Vector3(0.28, 0.28, 1.15), "colour": "BRASS", "attach": "world", "blend": "add", "shape": "point", "align": true, "lens": true, "glow": 1.35, "owner": "machine"},
	"steel_spark": {"pool": 2, "max": 10, "life": 0.22, "speed": [6.0, 11.0], "spread": 60.0, "gravity": -16.0,
		"size": Vector3(0.24, 0.24, 0.95), "colour": "SLATE_INK", "attach": "world", "blend": "add", "shape": "point", "align": true, "lens": true, "glow": 1.1, "owner": "machine"},
	"arc_fizz": {"pool": 6, "max": 14, "life": 0.18, "speed": [10.0, 18.0], "spread": 180.0, "gravity": 0.0,
		"size": Vector3(0.55, 0.55, 1.65), "colour": "ANCIENT", "attach": "world", "blend": "add", "shape": "point", "align": true, "lens": true, "glow": 1.5, "owner": "machine"},
	"arc_crawl": {"pool": 12, "max": 10, "life": 0.25, "speed": [0.5, 1.5], "spread": 180.0, "gravity": 0.0,
		"size": 0.72, "colour": "ANCIENT", "attach": "persist", "blend": "add", "shape": "ring", "ring_m": 1.1, "lens": true, "glow": 2.0, "owner": "machine"},
	"seam_motes": {"pool": 6, "max": 12, "life": 0.9, "speed": [1.0, 3.0], "spread": 25.0, "gravity": 2.5,
		"size": 0.52, "colour": "ANCIENT", "attach": "world", "blend": "add", "shape": "ring", "ring_m": 0.8, "lens": true, "glow": 1.9, "owner": "machine"},
	"daze_halo": {"pool": 6, "max": 6, "life": 1.2, "speed": [0.0, 0.0], "spread": 0.0, "gravity": 0.0, "local": true, "scale": [2.15, 2.35],
		"size": 0.6, "colour": "SAND", "attach": "persist", "blend": "mix", "shape": "ring", "ring_m": 1.35, "look": "star", "warm": true, "owner": "machine"},
	"fuse_sputter": {"pool": 4, "max": 6, "life": 0.3, "speed": [1.5, 3.5], "spread": 50.0, "gravity": -6.0,
		"size": 0.08, "colour": "AMBER", "attach": "persist", "blend": "add", "shape": "point", "glow": 2.0, "owner": "machine"},
	"phase_ring": {"pool": 2, "max": 64, "life": 0.6, "speed": [0.0, 0.0], "radial": [16.0, 18.0], "spread": 0.0, "gravity": 0.0,
		"size": 0.35, "colour": "row", "attach": "world", "blend": "mix", "shape": "ring", "ring_m": 1.5, "owner": "machine"},
	"shell_shards": {"pool": 3, "max": 16, "life": 1.1, "speed": [6.0, 12.0], "spread": 60.0, "gravity": -24.0, "spin": 600.0,
		"size": Vector3(0.3, 0.06, 0.22), "colour": "VERDIGRIS", "attach": "world", "blend": "mix", "shape": "point", "owner": "machine"},
	"plate_chunks": {"pool": 3, "max": 16, "life": 1.1, "speed": [6.0, 12.0], "spread": 60.0, "gravity": -24.0, "spin": 600.0,
		"size": Vector3(0.34, 0.08, 0.28), "colour": "RUST", "attach": "world", "blend": "mix", "shape": "point", "owner": "machine"},
}

# Per-spec visual style passed via instance uniform `fx_style` so specs share one GPU shader/material per look
# while cleanly separating Fleet dieselpunk (1.0), Old Works ancient ceramic/arc (2.0), Dig basalt (2.0 on puff),
# Highdraft airy slate (3.0 on puff) and a blow's own dust (4.0 on puff).
const SPEC_STYLE := {
	"steam_puff": 1.0,
	"steam_jet": 1.0,
	"cache_wisp": 2.0,
	"dig_dust": 2.0,
	"net_dust": 3.0,
	"slam_dust": 4.0,
	"brass_spark": 1.0,
	"steel_spark": 1.0,
	"cache_ember": 1.0,
	"fuse_sputter": 1.0,
	"plate_chunks": 1.0,
	"phase_ring": 1.0,
	"arc_fizz": 2.0,
	"arc_crawl": 2.0,
	"seam_motes": 2.0,
	"shell_shards": 2.0,
}

const _HEAD := """
shader_type spatial;
render_mode %s;
#include "res://assets/shaders/horde_effects.gdshaderinc"
instance uniform vec4 tint : source_color = vec4(1.0);
// How far a hot particle starts toward white; it cools over its life (FlashGuard.whiten scales it).
instance uniform float heat = 0.0;
// 0 = standard/combat, 1 = Fleet dieselpunk/furnace, 2 = Old Works ancient/Dig basalt, 3 = Highdraft airy slate.
instance uniform float fx_style = 0.0;
// Palette.CHARCOAL, set from GDScript so the engine converts it to linear light (a literal would not be).
uniform vec3 ink_colour : source_color;
varying float v_life;
varying float v_seed;
float seed_of(int id) {
	return fract(sin(float(id) * 12.9898 + 78.233) * 43758.5453);
}
"""
const LENS_FADE := Vector2(1.5, 4.0)
const _OWN_FADE := "	ALPHA *= smoothstep(lens_fade.x, lens_fade.y, length(VERTEX));\n"
# What is left right before the lens of a burst that nothing else tells of: pieces no larger than this share of their way
# off, and none of them on the ball. `near_left` 0: nothing is left.
const NEAR_SHARE := 0.06
const _NEAR_LEFT := """
uniform vec2 lens_fade = vec2(-1.0, 0.0);
uniform float near_scale = 0.0;
instance uniform float near_left = 0.0;
"""
# A fast ball leaves its streaks standing in the air and the eye flies through them. A streak this near the eye would be a
# flat fan across the picture, so it shrinks to nothing on the way in.
const LENS_SHRINK := Vector2(3.0, 8.0)
const _FACING := """
void vertex() {
	horde_ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	v_life = INSTANCE_CUSTOM.y;
	v_seed = seed_of(INSTANCE_ID);
	float c = cos(INSTANCE_CUSTOM.x);
	float s = sin(INSTANCE_CUSTOM.x);
	mat4 facing = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
	facing = facing * mat4(vec4(c, -s, 0.0, 0.0), vec4(s, c, 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	float k = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * facing * mat4(vec4(k, 0.0, 0.0, 0.0), vec4(0.0, k, 0.0, 0.0), vec4(0.0, 0.0, k, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
"""
const _BILLBOARD := _FACING + "}\n"
# Smoke thins over a quarter of its width before a floor or wall, so a big cloud does it over more metres than a small one.
# Fresh dust starts at the wall itself, so there it thins over much less.
const _PUFF_VERTEX := "varying flat float v_soft;\nvarying flat vec2 v_light;" + _FACING + """	v_soft = abs(VERTEX.x) * k * mix(0.06, 0.5, smoothstep(0.12, 0.35, INSTANCE_CUSTOM.y));
	// The card is turned by its own angle. The light is turned back by it, so the dark side is always below.
	v_light = vec2(-0.53 * c - 0.85 * s, 0.85 * c - 0.53 * s);
}
"""
# The first card is the ring: it lies on the ground round the blow, as wide as its age says. It is drawn a little
# nearer to the eye, at the same size, so uneven ground does not cut it. Every other card is a chip of grit.
const _FRONT_VERTEX := "// The ring lasts this share of its life and runs this many metres from the middle.\nconst float RING_GONE = 0.62;\nconst float RING_M = 4.2;\n// The middle of the blow: a particle knows only its own place.\ninstance uniform vec3 middle = vec3(0.0);\n// Which way the ground faces there.\ninstance uniform vec3 ground = vec3(0.0, 1.0, 0.0);\n// The share of the chips that fly.\ninstance uniform float grit = 1.0;\nvarying flat float v_ring;" + _FACING + """	v_ring = INSTANCE_ID == 0 ? 1.0 : 0.0;
	if (v_ring > 0.5) {
		float open = 1.0 - pow(1.0 - clamp(v_life / RING_GONE, 0.0, 1.0), 2.5);
		vec2 flat_at = sign(VERTEX.xy) * mix(0.9, RING_M, open);
		vec3 on = vec3(flat_at.x, 0.05 - (ground.x * flat_at.x + ground.z * flat_at.y) / ground.y, flat_at.y);
		vec3 lies = (VIEW_MATRIX * vec4(middle + on, 1.0)).xyz;
		MODELVIEW_MATRIX = mat4(1.0);
		VERTEX = lies * (1.0 - min(0.4, 0.5 / max(0.01, length(lies))));
	} else if (v_seed > grit) {
		VERTEX = vec3(0.0);
	}
}
"""
const _LOOKS := {
	"front": ["unshaded, cull_disabled, blend_mix, depth_draw_never", "front", """
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	vec3 base = tint.rgb * COLOR.rgb;
	if (v_ring > 0.5) {
		float r = length(p);
		float aa = max(fwidth(r), 0.003);
		float age = clamp(v_life / RING_GONE, 0.0, 1.0);
		float lip = mix(0.075, 0.03, age);
		float wake = mix(0.22, 0.10, age);
		// Hard outside, a pale lip, and a short drag of dust behind it that is darker than sand.
		float front = 1.0 - smoothstep(1.0 - aa, 1.0, r);
		float on_lip = smoothstep(1.0 - lip - aa, 1.0 - lip, r);
		float drag = smoothstep(1.0 - lip - wake, 1.0 - lip, r);
		ALBEDO = mix(base * vec3(0.30, 0.24, 0.20), mix(base, vec3(0.93, 0.86, 0.70), 0.7), on_lip);
		ALPHA = front * mix(drag * drag * 0.5, 0.92, on_lip) * (1.0 - smoothstep(0.45, 1.0, age));
	} else {
		// A broken chip: a lit face above, a dark one below.
		vec2 q = vec2(p.x + p.y * (v_seed - 0.5), p.y * (1.15 + v_seed * 0.7));
		float edge = max(abs(q.x) * 0.85 + abs(q.y) * 0.55, abs(q.y) + q.x * 0.22);
		float aa = max(fwidth(edge), 0.02);
		ALBEDO = mix(base * vec3(0.20, 0.155, 0.13), base * (0.8 + 0.3 * v_seed), step(p.y, 0.25 * p.x - 0.05));
		ALPHA = 1.0 - smoothstep(0.86 - aa, 0.86, edge);
	}
	ALPHA *= horde_coverage(VERTEX, horde_ball_view);
}
"""],
	"puff": ["unshaded, cull_disabled, blend_mix, depth_draw_never", "puff", """
uniform vec2 lens_fade = vec2(1.5, 4.0);
uniform sampler2D erosion_mask : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
// The atlas is a web of sharp cells. Blurred this far, only slow light and dark is left of it.
const float SOFT_LOD = 4.0;
void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	float age = clamp(v_life, 0.0, 1.0);
	vec3 slow = textureLod(erosion_mask, UV * 0.44 + vec2(v_seed * 7.3, v_seed * 3.7 - age * 0.06), SOFT_LOD).rgb - 0.5;
	// Lumps push the edge in and out and leave the middle whole. Nothing is cut: the puff thins outward and with age.
	float r = length(p);
	r += (slow.r * 0.9 + slow.g * 0.45) * smoothstep(0.1, 0.6, r);
	// Soot is dark and hides more than its size, so it stays smaller than steam.
	float reach = fx_style > 1.5 && fx_style < 2.5 ? 0.0 : (fx_style > 0.5 && fx_style < 1.5 ? 0.09 : mix(0.06, 0.04, smoothstep(0.12, 0.3, age)));
	float body = (1.0 - smoothstep(0.30 + reach, 0.75 + reach, r)) * (1.0 - smoothstep(0.72, 1.0, length(p)));
	// Thickest while the blow is fresh.
	float thin = (1.0 - smoothstep(0.08, 0.78, age)) * (fx_style < 0.5 ? mix(1.12, 0.78, smoothstep(0.15, 0.45, age)) : 1.0);
	float light = 0.47 + 0.68 * dot(p, v_light) + slow.g * 0.6 + slow.b * 0.3;
	float lit = smoothstep(0.05, 0.80, light);
	vec3 base = tint.rgb * COLOR.rgb;
	vec3 col_hi = mix(base * 1.15, vec3(0.86, 0.80, 0.66), 0.42);
	vec3 col_sh = base * vec3(0.25, 0.195, 0.165);
	if (fx_style > 3.5) {
		// A blow's dust: pale on top and dark at the foot, so it stands off pale sand and dark rock alike. It is
		// thinner than fresh dust but keeps that for most of its life.
		thin = 0.86 * (1.0 - smoothstep(0.42, 0.92, age));
		lit = smoothstep(0.22, 0.66, light);
		col_hi = mix(base * 1.25, vec3(0.90, 0.82, 0.66), 0.5);
		col_sh = base * vec3(0.20, 0.155, 0.13);
	} else if (fx_style > 2.5) {
		// Highdraft: ivory light, sky shadow.
		col_hi = mix(base, vec3(0.768, 0.753, 0.610), 0.72);
		col_sh = mix(base * 0.62, vec3(0.407, 0.533, 0.578), 0.68);
	} else if (fx_style > 1.5) {
		// Dig: basalt soot, brown-grey. It has no glow of its own, for orange tells the player to hit. Its lit side stands off
		// dark rock, its shaded one off sand.
		lit = smoothstep(0.30, 0.68, light);
		col_hi = vec3(0.230, 0.190, 0.155);
		col_sh = vec3(0.009, 0.007, 0.006);
	} else if (fx_style > 0.5) {
		// Fleet: steam with soot in its shadow.
		col_hi = mix(base * 1.05, vec3(0.78, 0.68, 0.48), 0.42);
		col_sh = mix(base * 0.62, vec3(0.095, 0.075, 0.058), 0.3);
	}
	ALBEDO = mix(col_sh, col_hi, lit);
	// It thins where it meets the floor or a wall.
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, textureLod(depth_texture, SCREEN_UV, 0.0).r, 1.0);
	float room = VERTEX.z - behind.z / behind.w;
	ALPHA = clamp(tint.a, 0.48, 0.72) * body * thin * smoothstep(0.0, 0.16, COLOR.a) * smoothstep(0.0, v_soft, room);
	ALPHA *= smoothstep(lens_fade.x, lens_fade.y, length(VERTEX));
	ALPHA *= horde_coverage(VERTEX, horde_ball_view);
}
"""],
	"glow": ["unshaded, cull_disabled, blend_add, depth_draw_never", "billboard", """
uniform vec2 lens_fade = vec2(1.5, 4.0);
uniform sampler2D erosion_mask : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D radial_mask : filter_linear_mipmap, repeat_disable, hint_default_white;
uniform sampler2D wind_mask : filter_linear_mipmap, repeat_disable, hint_default_white;
void fragment() {
	vec2 uv_p = vec2(v_seed > 0.5 ? (1.0 - UV.x) : UV.x, UV.y);
	vec2 p = uv_p * 2.0 - 1.0;
	float g = max(COLOR.r, max(COLOR.g, COLOR.b));
	vec3 base = tint.rgb * min(COLOR.rgb, vec3(1.0));
	float life_cut = mix(0.08, 0.74, pow(clamp(v_life, 0.0, 1.0), 1.35));
	float mask = 0.0;
	vec3 col = base;
	if (fx_style > 1.5) {
		// Old Works: crisp forked geometric bolts strictly gated inside radial_mask.g (ZERO full-quad Voronoi spiderweb!).
		float arc = texture(radial_mask, uv_p).g;
		float web = texture(erosion_mask, uv_p * 1.25 + vec2(v_seed * 0.67, v_seed * 0.29)).b;
		vec2 q = abs(p);
		float diamond = 1.0 - smoothstep(0.18, 0.72, q.x * 1.35 + q.y * 0.85);
		float bolt = pow(max(arc, 0.0), 0.68) * (0.86 + 0.24 * web);
		mask = v_seed > 0.65 ? max(bolt, diamond * 0.95) : bolt;
		float aa = max(fwidth(mask), 0.015);
		if (mask < life_cut) {
			discard;
		}
		float band = mask - life_cut;
		float limb_t = smoothstep(0.05 - aa, 0.16 + aa, band);
		float core_t = smoothstep(0.34 - aa, 0.52 + aa, band);
		// Split cleanly between vivid saturated #9DEA72 electric lime and #93EBD0 aqua-cyan (zero whiteout!).
		bool is_lime = v_seed > 0.42;
		vec3 petrol_rim = vec3(0.020, 0.120, 0.140);
		vec3 bolt_limb = is_lime ? vec3(0.28, 0.90, 0.06) : vec3(0.06, 0.82, 0.62);
		vec3 mint_core = is_lime ? vec3(0.56, 0.96, 0.24) : vec3(0.32, 0.94, 0.78);
		col = mix(petrol_rim, bolt_limb, limb_t);
		col = mix(col, mint_core, core_t * 0.72);
		ALBEDO = col;
		ALPHA = clamp(tint.a * smoothstep(0.0, 0.14, COLOR.a) * smoothstep(0.0, 0.04 + aa, band) * 0.72, 0.0, 0.74);
	} else if (fx_style > 0.5) {
		// Dig incandescent molten slag splash & embers: blazing #D96E2C -> #F09736 -> #F4C155 -> #FDEF98 core!
		float ember = texture(radial_mask, uv_p).b;
		float drop = 1.0 - smoothstep(0.24, 0.94, length(vec2(p.x * 1.18, p.y * 0.88 - 0.06)));
		float spark = texture(erosion_mask, uv_p * 1.2 + vec2(v_seed * 0.43, v_seed * 0.81)).b;
		mask = max(ember * 1.15, drop * (0.68 + 0.40 * spark));
		float aa = max(fwidth(mask), 0.015);
		if (mask < life_cut) {
			discard;
		}
		float band = mask - life_cut;
		float mid_t = smoothstep(0.06 - aa, 0.18 + aa, band);
		float gold_t = smoothstep(0.20 - aa, 0.36 + aa, band);
		float core_t = smoothstep(0.38 - aa, 0.56 + aa, band);
		vec3 slag_red = vec3(0.760, 0.140, 0.018);
		vec3 molten_orange = vec3(0.950, 0.320, 0.032);
		vec3 molten_gold = vec3(1.020, 0.580, 0.090);
		vec3 hot_yellow = vec3(1.060, 0.880, 0.280);
		col = mix(slag_red, molten_orange, mid_t);
		col = mix(col, molten_gold, gold_t);
		col = mix(col, hot_yellow, core_t * 0.85);
		ALBEDO = col;
		ALPHA = clamp(tint.a * smoothstep(0.0, 0.16, COLOR.a) * smoothstep(0.0, 0.05 + aa, band) * 0.76, 0.0, 0.80);
	} else {
		// Serrated comic shockwave / impact burst (14-spike fracture ring -> angular cinders).
		float ring = texture(wind_mask, uv_p).b;
		float shard = texture(erosion_mask, uv_p * 1.2 + vec2(v_seed * 0.31, v_seed * 0.77)).g;
		mask = ring * (0.76 + 0.24 * shard);
		float aa = max(fwidth(mask), 0.015);
		if (mask < life_cut) {
			discard;
		}
		float band = mask - life_cut;
		float core_t = smoothstep(0.18 - aa, 0.36 + aa, band);
		float hot = clamp(heat * (1.0 - v_life) * core_t * 0.45, 0.0, 0.55);
		col = mix(base * 0.85, min(base * 1.15 + vec3(0.04), vec3(1.05)), core_t);
		ALBEDO = mix(col, vec3(0.98, 0.92, 0.72), hot);
		ALPHA = tint.a * COLOR.a * smoothstep(0.0, 0.10 + aa, band) * clamp(0.62 + 0.08 * min(g, 2.0), 0.0, 0.74);
	}
""" + _OWN_FADE + """}
"""],
	"streak": ["unshaded, cull_disabled, %s", "streak", """
uniform sampler2D erosion_mask : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D radial_mask : filter_linear_mipmap, repeat_disable, hint_default_white;
void fragment() {
	float along = UV.y;
	float across = abs(UV.x * 2.0 - 1.0);
	float w = fx_style > 1.5 ? 0.98 : mix(1.0, 0.28, along);
	vec2 uv_s = vec2(v_seed > 0.5 ? (1.0 - UV.x) : UV.x, UV.y);
	float life_cut = mix(0.08, 0.72, pow(clamp(v_life, 0.0, 1.0), 1.30));
	float mask_val = 0.0;
	if (fx_style > 1.5) {
		// Old Works arc_fizz: thick crisp forked geometric lightning gated strictly inside radial_mask.g (ZERO spiderweb!).
		float arc = texture(radial_mask, uv_s).g;
		float ridge = texture(erosion_mask, uv_s * vec2(1.1, 1.5) + vec2(v_seed * 0.71, v_seed * 0.19)).b;
		mask_val = pow(max(arc, 0.0), 0.66) * (0.86 + 0.24 * ridge);
	} else {
		// Fleet brass spark & combat streaks: bold directional spearhead cone + axial diamond slivers.
		float spear = texture(radial_mask, uv_s).b;
		float slit = texture(erosion_mask, uv_s * vec2(1.4, 0.9) + vec2(v_seed * 0.53, v_seed * 0.27)).a;
		mask_val = spear * (0.76 + 0.34 * slit);
	}
	float aa = max(fwidth(mask_val), 0.015);
	if (mask_val < life_cut) {
		discard;
	}
	float band = mask_val - life_cut;
	float body = smoothstep(0.0, aa * 1.1, band) * (1.0 - smoothstep(w * 0.84, w, across));
	float tip = 1.0 - smoothstep(0.88, 1.0, 1.0 - along);
	float core = smoothstep(0.26 - aa, 0.44 + aa, band) * (1.0 - along * 0.50);
	float hot = clamp(heat * (1.0 - v_life) * core * 0.26, 0.0, 0.30);
	vec3 base_tint = tint.rgb * %s;
	if (fx_style > 1.5) {
		// Vivid split between #9DEA72 electric lime and #93EBD0 aqua-cyan forked bolts (zero white capillary bush!).
		float edge_t = 1.0 - smoothstep(0.04, max(0.11, aa * 1.6), band);
		bool is_lime = v_seed > 0.40;
		vec3 bolt_col = is_lime ? vec3(0.28, 0.90, 0.06) : vec3(0.06, 0.82, 0.62);
		vec3 core_col = is_lime ? vec3(0.56, 0.96, 0.24) : vec3(0.32, 0.94, 0.78);
		base_tint = mix(bolt_col, core_col, core * 0.70);
		base_tint = mix(base_tint, vec3(0.020, 0.120, 0.140), edge_t * 0.68);
		hot *= 0.15;
	} else if (fx_style > 0.5) {
		// True-linear Fleet brass sparks (#9B6E40 bronze rim -> #D9A85E brass mid -> #F8E3A1 warm gold core!).
		vec3 bronze_edge = vec3(0.260, 0.110, 0.032);
		vec3 brass_mid = vec3(0.740, 0.420, 0.105);
		vec3 brass_hi = vec3(0.960, 0.760, 0.290);
		base_tint = mix(bronze_edge, brass_mid, smoothstep(0.05, 0.18, band));
		base_tint = mix(base_tint, brass_hi, core * 0.85);
		hot *= 0.18;
	} else {
		// Combat crit/spark streaks: deep saturated inner fill so bright amber pops hard inside solid charcoal keyline!
		vec3 sat_mid = mix(base_tint * 0.88, base_tint * base_tint * 1.35 + base_tint * 0.35, 0.55);
		base_tint = mix(sat_mid, min(base_tint * 1.25 + vec3(0.08, 0.06, 0.01), vec3(1.08)), core * 0.75);
		hot *= 0.32;
	}
	ALBEDO = mix(base_tint, vec3(1.0), hot);%s
	ALPHA = clamp(tint.a * smoothstep(0.0, 0.14, COLOR.a) * body * tip * (fx_style > 1.5 ? 0.72 : (fx_style > 0.5 ? 0.78 : 1.0)), 0.0, 0.98)%s;
	ALPHA *= horde_coverage(VERTEX, horde_ball_view);
}
"""],
	"chunk": ["diffuse_toon, specular_disabled, cull_disabled, blend_mix, depth_draw_opaque", "chunk", """
void fragment() {
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float aa = max(fwidth(facing), 0.018);
	vec3 base = tint.rgb * min(COLOR.rgb, vec3(1.0)) * (0.86 + 0.24 * v_seed);
	float rim_ink = 1.0 - smoothstep(0.24 - aa, 0.40 + aa, facing);
	float bevel_hi = smoothstep(0.72 - aa, 0.86 + aa, facing);
	if (fx_style > 1.5) {
		// Old Works cast-ceramic shard: crisp petrol-verdigris stone with luminous #9DFF3C/#8BF0D3 fractured glaze edge.
		vec3 ceramic = mix(base * 0.92, base * 1.18 + vec3(0.03, 0.08, 0.07), bevel_hi);
		float glaze_seam = smoothstep(0.36, 0.50, facing) * (1.0 - smoothstep(0.50, 0.62, facing));
		ceramic = mix(ceramic, vec3(0.62, 1.0, 0.28), glaze_seam * 0.55);
		ALBEDO = mix(ceramic, vec3(0.04, 0.08, 0.08), rim_ink * 0.92);
		ROUGHNESS = 0.55;
		RIM = 0.35;
		RIM_TINT = 0.8;
	} else if (fx_style > 0.5) {
		// Fleet rusted iron plate chunk: weathered oxide iron with chipped steel/brass bevel & heavy pitch-ink contour.
		vec3 iron = mix(base * 0.84, mix(base * 1.18, vec3(0.84, 0.68, 0.36), 0.30), bevel_hi);
		ALBEDO = mix(iron, vec3(0.03, 0.03, 0.025), rim_ink * 0.94);
		ROUGHNESS = 0.72;
		RIM = 0.28;
		RIM_TINT = 0.55;
	} else {
		// Chunky faceted basalt/salvage debris with bold comic charcoal rim.
		vec3 stone = mix(base * 0.88, base * 1.14, bevel_hi);
		ALBEDO = mix(stone, ink_colour, rim_ink * 0.90);
		ROUGHNESS = 0.90;
		RIM = 0.25;
		RIM_TINT = 0.6;
	}
}
"""],
	"star": ["unshaded, cull_disabled, blend_mix, depth_draw_opaque", "billboard", """
void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	float r = length(p);
	// Five points, one straight up: 1 at a tip, 0 in a notch.
	float tip = pow(0.5 + 0.5 * cos(5.0 * (atan(p.y, p.x) - 1.5708)), 2.0);
	float edge = mix(0.46, 0.97, tip);
	if (r > edge) {
		discard;
	}
	vec3 base = tint.rgb * COLOR.rgb;
	vec3 fill = mix(base, mix(base, vec3(1.0), 0.62), step(r, edge * 0.45));
	ALBEDO = mix(fill, ink_colour, step(edge - 0.25, r));
	ALPHA = tint.a * COLOR.a;
}
"""],
	"bead": ["unshaded, cull_disabled, blend_mix, depth_draw_opaque", "billboard", """
uniform sampler2D radial_mask : filter_linear_mipmap, repeat_disable, hint_default_white;
uniform sampler2D wind_mask : filter_linear_mipmap, repeat_disable, hint_default_white;
void fragment() {
	vec2 uv_p = vec2(v_seed > 0.5 ? (1.0 - UV.x) : UV.x, UV.y);
	vec2 p = UV * 2.0 - 1.0;
	float life_cut = mix(0.12, 0.80, pow(clamp(v_life, 0.0, 1.0), 1.25));
	vec3 base = tint.rgb * COLOR.rgb;
	if (fx_style > 1.5) {
		// Old Works angular geometric chevron & crystal rune ticks (zero circular kiwi slices!).
		vec2 q = abs(p);
		float diamond = 1.0 - smoothstep(0.32, 0.82, q.x * 1.25 + q.y * 0.88);
		float chevron = clamp(1.0 - abs(abs(p.x) * 0.95 - (p.y + 0.38)) / 0.22, 0.0, 1.0) * step(abs(p.x), 0.78) * step(abs(p.y), 0.74);
		float rune = texture(radial_mask, uv_p).g;
		float mask = v_seed > 0.45 ? max(chevron * 0.92, rune * 0.88) : max(diamond * 0.95, rune * 0.82);
		float aa = max(fwidth(mask), 0.016);
		if (mask < life_cut) {
			discard;
		}
		float band = mask - life_cut;
		float rim_ink = 1.0 - smoothstep(0.0, max(0.11, aa * 1.4), band);
		float core_t = smoothstep(0.16 - aa, 0.30 + aa, band);
		vec3 aqua_face = mix(vec3(0.12, 0.74, 0.54), vec3(0.32, 0.82, 0.14), v_seed * 0.58);
		vec3 fill = mix(aqua_face, vec3(0.56, 0.90, 0.58), core_t * 0.75);
		float hot = clamp(heat * (1.0 - v_life) * core_t * 0.22, 0.0, 0.30);
		fill = mix(fill, vec3(0.92, 1.0, 0.92), hot);
		ALBEDO = mix(fill, vec3(0.015, 0.042, 0.052), rim_ink * 0.95);
		ALPHA = clamp(tint.a * smoothstep(0.0, 0.14, COLOR.a), 0.0, 0.96);
	} else if (fx_style > 0.5) {
		// Fleet ground ring: crisp charcoal-rimmed oil/dust puffs alternating with fiery amber/brass shards (zero white gears!).
		float puff_m = texture(radial_mask, uv_p).r;
		float spark_m = texture(radial_mask, uv_p).b;
		bool is_spark = v_seed > 0.55;
		float mask = is_spark ? spark_m : puff_m;
		float aa = max(fwidth(mask), 0.016);
		if (mask < life_cut) {
			discard;
		}
		float band = mask - life_cut;
		float rim_ink = 1.0 - smoothstep(0.0, max(0.12, aa * 1.4), band);
		float core_t = smoothstep(0.18 - aa, 0.32 + aa, band);
		vec3 fill = is_spark
			? mix(vec3(0.74, 0.20, 0.035), vec3(0.92, 0.56, 0.11), core_t)
			: mix(vec3(0.075, 0.052, 0.036), vec3(0.45, 0.32, 0.17), core_t);
		ALBEDO = mix(fill, vec3(0.012, 0.012, 0.010), rim_ink * 0.96);
		ALPHA = clamp(tint.a * smoothstep(0.0, 0.14, COLOR.a), 0.0, 0.96);
	} else {
		// Combat serrated explosive shockwave burst: stepped fiery orange-gold inside crisp charcoal ink!
		float ring = texture(wind_mask, uv_p).b;
		float aa = max(fwidth(ring), 0.016);
		if (ring < life_cut) {
			discard;
		}
		float band = ring - life_cut;
		float rim_ink = 1.0 - smoothstep(0.0, max(0.10, aa * 1.4), band);
		float core_t = smoothstep(0.18 - aa, 0.32 + aa, band);
		vec3 fill = mix(mix(base * 0.85, vec3(0.815, 0.100, 0.040), 0.52), mix(base, vec3(0.945, 0.585, 0.145), 0.58), core_t);
		float hot = clamp(heat * (1.0 - v_life) * core_t * 0.28, 0.0, 0.36);
		fill = mix(fill, vec3(0.98, 0.88, 0.42), hot);
		ALBEDO = mix(fill, ink_colour, rim_ink * 0.95);
		ALPHA = tint.a * COLOR.a;
	}
}
"""],
}
const _STREAK_VERTEX := """
uniform vec2 lens_shrink = vec2(3.0, 8.0);
void vertex() {
	horde_ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	v_life = INSTANCE_CUSTOM.y;
	v_seed = seed_of(INSTANCE_ID);
	vec3 along = MODEL_MATRIX[1].xyz;
	float len = length(along);
	along /= max(len, 0.0001);
	vec3 to_eye = normalize(CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz);
	vec3 side = cross(along, to_eye);
	side = length(side) > 0.0001 ? normalize(side) : normalize(INV_VIEW_MATRIX[0].xyz);
	float near = smoothstep(lens_shrink.x, lens_shrink.y, distance(CAMERA_POSITION_WORLD, MODEL_MATRIX[3].xyz));
	len *= near;
	float wid = length(MODEL_MATRIX[0].xyz) * near;
	mat4 facing = mat4(vec4(side * wid, 0.0), vec4(along * len, 0.0), vec4(cross(side, along), 0.0), MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = VIEW_MATRIX * facing;
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}
"""
const _CHUNK_VERTEX := """
void vertex() {
	v_life = INSTANCE_CUSTOM.y;
	v_seed = seed_of(INSTANCE_ID);
	vec3 axis = normalize(vec3(v_seed - 0.5, 0.6, fract(v_seed * 7.13) - 0.5));
	float a = INSTANCE_CUSTOM.x + v_seed * 6.283;
	float c = cos(a);
	float s = sin(a);
	mat3 turn = mat3(c) + (1.0 - c) * outerProduct(axis, axis) + s * mat3(vec3(0.0, axis.z, -axis.y), vec3(-axis.z, 0.0, axis.x), vec3(axis.y, -axis.x, 0.0));
	horde_ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
	vec3 p = MODELVIEW_MATRIX[3].xyz;
	float cone = length(p.xy) - max(0.0, -p.z) * 0.32;
	float clear = smoothstep(0.8, 1.5, cone);
	VERTEX = (turn * VERTEX) * clear * horde_coverage(p, horde_ball_view);
	NORMAL = turn * NORMAL;
}
"""
const HEAT := {"glow": 0.55, "streak": 0.7, "bead": 0.35, "puff": 0.0, "chunk": 0.0, "star": 0.0, "front": 0.0}

const _EROSION_ATLAS: Texture2D = preload(EROSION_ATLAS_PATH)
const _RADIAL_MASKS: Texture2D = preload(RADIAL_MASKS_PATH)
const _WIND_RIBBON: Texture2D = preload(WIND_RIBBON_PATH)

static var _shaders := {}
static var _meshes := {}


static func reset_for_tests() -> void:
	_shaders.clear()
	_meshes.clear()


static func erosion_atlas() -> Texture2D:
	return _EROSION_ATLAS


static func radial_masks() -> Texture2D:
	return _RADIAL_MASKS


static func wind_ribbon() -> Texture2D:
	return _WIND_RIBBON


static func style_of(id: String) -> float:
	return float(SPEC_STYLE.get(id, 0.0))


# Match the particle cutout in _CHUNK_VERTEX. A whole mesh has to
# clear the cone, including the corner nearest the chase lens.
static func debris_clear(camera: Camera3D, centre: Vector3, radius: float) -> bool:
	if camera == null:
		return true
	var p := camera.get_camera_transform().affine_inverse() * centre
	return Vector2(p.x, p.y).length() > radius * 1.06 + 0.8 + maxf(0.0, -p.z) * 0.32


static func lens_alpha(eye_m: float) -> float:
	return smoothstep(LENS_FADE.x, LENS_FADE.y, eye_m)


static func spec(id: String) -> Dictionary:
	return SPECS.get(id, {})


static func effects(kind: String, variant := "") -> Dictionary:
	var row := EventKinds.juice(kind)
	if variant != "" and row.has(variant) and row[variant].has("fx"):
		return row[variant]["fx"]
	if variant != "" and row.has(variant) and not row[variant].is_empty():
		return row[variant]
	return row.get("fx", {})


static func colour(id: String, kind: String) -> Color:
	var source: String = spec(id).get("colour", "row")
	if source == "row":
		return EventKinds.color(kind)
	var named: Dictionary = (Palette as Script).get_script_constant_map()
	var tint: Color = named.get(source, Palette.SAND)
	tint.a = float(spec(id).get("alpha", 1.0))
	return tint


static func ceiling(owner := "vfx") -> int:
	var total := 0
	for id in SPECS:
		if SPECS[id].get("owner", "vfx") == owner:
			total += int(SPECS[id]["pool"]) * int(SPECS[id]["max"])
	return total


static func look(id: String) -> String:
	var s := spec(id)
	if s.is_empty():
		return ""
	if s.has("look"):
		return s["look"]
	if s["size"] is Vector3:
		if s.get("align", false):
			return "streak"
		return "chunk"
	if s["blend"] == "add":
		return "glow"
	if s.get("colour", "row") == "row":
		return "bead"
	return "puff"


static func _material(id: String) -> ShaderMaterial:
	var s := spec(id)
	if not s.get("lens", false):
		return look_material(look(id), s["blend"])
	# With distances of its own: the player's own light keeps its look.
	var key: String = "lens:" + id
	if not _shaders.has(key):
		var thins := look_material(look(id), s["blend"], true).duplicate() as ShaderMaterial
		var drawn: Vector2 = (look_mesh(look(id), s["size"], s["blend"]) as QuadMesh).size
		LoosePaint.own(thins, LoosePaint.clearance(maxf(drawn.x, drawn.y) * float(s.get("scale", SCALE)[1])), true)
		if look(id) != "streak":
			thins.set_shader_parameter("near_scale", NEAR_SHARE / maxf(drawn.x, drawn.y))
		_shaders[key] = thins
	return _shaders[key]


static func look_material(kind: String, blend := "mix", lens := false) -> ShaderMaterial:
	var key := kind + ":" + (blend if kind == "streak" else ("lens" if lens else ""))
	if not _shaders.has(key):
		var row: Array = _LOOKS[kind]
		var modes: String = row[0]
		var body: String = row[2]
		if kind == "streak":
			modes = modes % ("blend_add, depth_draw_never" if blend == "add" else "blend_mix, depth_draw_opaque")
			var ink := "\n\tfloat s_ink = max(smoothstep(w * 0.48, w * 0.54, across), 1.0 - smoothstep(0.13, max(0.24, aa * 2.2), band));\n\tALBEDO = mix(ALBEDO, ink_colour, s_ink);\n\tALBEDO = mix(ALBEDO, vec3(0.014, 0.013, 0.011), s_ink * 0.88);"
			body = body % (["min(COLOR.rgb, vec3(1.0))", "", " * (1.0 - smoothstep(0.0, 1.0, across)) * 0.86 * smoothstep(lens_fade.x, lens_fade.y, length(VERTEX))"] if blend == "add" else ["COLOR.rgb", ink, ""])
		if kind == "streak" and blend == "add":
			body = "\nuniform vec2 lens_fade = vec2(-1.0, 0.0);" + body
		elif lens:
			# Its fade at the lens takes the place of the look's own.
			body = body.replace("uniform vec2 lens_fade = vec2(1.5, 4.0);\n", "").replace(_OWN_FADE, "")
			body = body.trim_suffix("}\n") + """	float off_ball = horde_sight_ball.w <= 0.0 || horde_ball_view.z >= 0.0 ? 1.0 : rim_coverage(VERTEX, horde_ball_view, horde_sight_ball.w);
	ALPHA *= max(smoothstep(lens_fade.x, lens_fade.y, length(VERTEX)), near_left * off_ball);
}
"""
		var vertex: String = {"billboard": _BILLBOARD, "puff": _PUFF_VERTEX, "front": _FRONT_VERTEX, "streak": _STREAK_VERTEX, "chunk": _CHUNK_VERTEX}[row[1]]
		if lens and kind != "streak":
			vertex = _NEAR_LEFT + vertex.replace("	float k = length(MODEL_MATRIX[0].xyz);\n", """	float k = length(MODEL_MATRIX[0].xyz);
	float off = length((VIEW_MATRIX * MODEL_MATRIX[3]).xyz);
	k = mix(k, mix(min(k, near_scale * off), k, smoothstep(lens_fade.x, lens_fade.y, off)), near_left);
""")
		var shader := Shader.new()
		shader.code = (_HEAD % modes) + vertex + body
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("ink_colour", Palette.CHARCOAL)
		var atlas := erosion_atlas()
		var rad := radial_masks()
		var wind := wind_ribbon()
		match kind:
			"puff":
				mat.set_shader_parameter("lens_fade", LENS_FADE)
				if atlas != null:
					mat.set_shader_parameter("erosion_mask", atlas)
			"glow":
				mat.set_shader_parameter("lens_fade", LENS_FADE)
				if atlas != null:
					mat.set_shader_parameter("erosion_mask", atlas)
				if rad != null:
					mat.set_shader_parameter("radial_mask", rad)
				if wind != null:
					mat.set_shader_parameter("wind_mask", wind)
			"streak":
				mat.set_shader_parameter("lens_shrink", LENS_SHRINK)
				if atlas != null:
					mat.set_shader_parameter("erosion_mask", atlas)
				if rad != null:
					mat.set_shader_parameter("radial_mask", rad)
			"bead":
				if rad != null:
					mat.set_shader_parameter("radial_mask", rad)
				if wind != null:
					mat.set_shader_parameter("wind_mask", wind)
		_shaders[key] = mat
	return _shaders[key]


static func bind_erosion(mat: ShaderMaterial, mask: Texture2D, cutoff := 0.08, rim := 0.16) -> void:
	if mat == null:
		return
	mat.set_shader_parameter("erosion_mask", mask)
	mat.set_shader_parameter("erosion_cutoff", clampf(cutoff, 0.0, 0.99) if mask != null else 0.0)
	mat.set_shader_parameter("erosion_rim", maxf(rim, 0.02))


static func unbind_erosion(mat: ShaderMaterial) -> void:
	if mat == null:
		return
	mat.set_shader_parameter("erosion_mask", null)
	mat.set_shader_parameter("erosion_cutoff", 0.0)


const HEAT_GROUP := &"fx_heat"

static func set_heat(p: GeometryInstance3D, kind := "") -> void:
	if kind == "":
		kind = p.get_meta("fx_look", "")
	if HEAT.has(kind):
		p.set_meta("fx_look", kind)
		var mat: Material = p.material_override
		if mat == null and p is GPUParticles3D:
			var gp := p as GPUParticles3D
			if gp.draw_pass_1 != null and gp.draw_pass_1.get_surface_count() > 0:
				mat = gp.draw_pass_1.surface_get_material(0)
		elif mat == null and p is MeshInstance3D:
			var mi := p as MeshInstance3D
			if mi.mesh != null and mi.mesh.get_surface_count() > 0:
				mat = mi.get_surface_override_material(0)
				if mat == null:
					mat = mi.mesh.surface_get_material(0)
		if mat is ShaderMaterial:
			p.set_instance_shader_parameter("heat", FlashGuard.whiten(HEAT[kind]))
		if not p.is_in_group(HEAT_GROUP):
			p.add_to_group(HEAT_GROUP)


static func material_of(p: GPUParticles3D) -> Material:
	return p.draw_pass_1.surface_get_material(0)


static func look_mesh(kind: String, size, blend := "mix") -> Mesh:
	var key := kind + ":" + blend + ":" + str(size)
	if _meshes.has(key):
		return _meshes[key]
	var mesh: Mesh
	match kind:
		"chunk":
			mesh = _shard(size if size is Vector3 else Vector3.ONE * float(size))
		"streak":
			var quad := QuadMesh.new()
			quad.size = Vector2(size.x * 2.4, maxf(size.y, size.z) * 1.15) if size is Vector3 else Vector2.ONE * float(size)
			mesh = quad
		_:
			var quad := QuadMesh.new()
			var scale_k := 1.42 if kind == "puff" else (1.35 if kind == "bead" or kind == "glow" else 1.0)
			var d: float = (size.x if size is Vector3 else float(size)) * scale_k
			quad.size = Vector2(d, d)
			mesh = quad
	_meshes[key] = mesh
	return mesh


static func _shard(size: Vector3) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var corners: Array[Vector3] = []
	for i in 8:
		var c := Vector3(-0.5 if i & 1 == 0 else 0.5, -0.5 if i & 2 == 0 else 0.5, -0.5 if i & 4 == 0 else 0.5)
		c *= Vector3(rng.randf_range(0.7, 1.15), rng.randf_range(0.7, 1.15), rng.randf_range(0.7, 1.15))
		corners.append(c * size * 1.15)
	corners[7] *= 0.45
	var faces := [[0, 2, 3, 1], [4, 5, 7, 6], [0, 1, 5, 4], [2, 6, 7, 3], [0, 4, 6, 2], [1, 3, 7, 5]]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for f in faces:
		for tri in [[f[0], f[1], f[2]], [f[0], f[2], f[3]]]:
			var a: Vector3 = corners[tri[0]]
			var b: Vector3 = corners[tri[1]]
			var c: Vector3 = corners[tri[2]]
			var n := (b - a).cross(c - a).normalized()
			if n.dot((a + b + c) / 3.0) < 0.0:
				n = -n
				var swap := b
				b = c
				c = swap
			for v in [a, c, b]:
				st.set_normal(n)
				st.add_vertex(v)
	return st.commit()


const BURST_POOL_CAP := 4
# The ring of a slam asks for the ground this far round the blow and so far above and below it. Steeper than this is a wall.
const GROUND_ROUND_M := 2.0
const GROUND_LOOKS_M := 3.0
const GROUND_FACES_UP := 0.5
const GROUND_ROUGH_M := 0.5


static func _process_material(id: String) -> ParticleProcessMaterial:
	var pm_key := "pm:" + id
	if _meshes.has(pm_key) and is_instance_valid(_meshes[pm_key]):
		return _meshes[pm_key] as ParticleProcessMaterial
	var s := spec(id)
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0.0, 0.0, -1.0) if s.get("forward", false) else (Vector3.DOWN if s.get("down", false) else Vector3.UP)
	pm.spread = s["spread"]
	pm.initial_velocity_min = s["speed"][0]
	pm.initial_velocity_max = s["speed"][1]
	if s.has("radial"):
		pm.radial_velocity_min = s["radial"][0]
		pm.radial_velocity_max = s["radial"][1]
	pm.gravity = Vector3(0.0, s["gravity"], 0.0)
	var glow: float = s.get("glow", 1.0)
	pm.color = Color(glow, glow, glow)
	pm.particle_flag_align_y = s.get("align", false)
	var sc: Array = s.get("scale", SCALE)
	pm.scale_min = sc[0]
	pm.scale_max = sc[1]
	if s.has("spin"):
		pm.angular_velocity_min = -float(s["spin"])
		pm.angular_velocity_max = float(s["spin"])
	if s["shape"] == "ring":
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		pm.emission_ring_axis = Vector3.UP
		pm.emission_ring_radius = s["ring_m"]
		pm.emission_ring_inner_radius = s["ring_m"] * 0.9
		pm.emission_ring_height = 0.0
	var fade := Curve.new()
	fade.add_point(Vector2(0.0, 1.0))
	var tail: float = s["tail"] if s.has("tail") else 0.88 if look(id) == "star" else (0.0 if s["blend"] == "add" or s.get("grow", false) else 0.35)
	fade.add_point(Vector2(1.0, tail))
	var fade_tex := CurveTexture.new()
	fade_tex.curve = fade
	pm.scale_curve = fade_tex
	if s.get("grow", false):
		var swell := Curve.new()
		swell.max_value = 2.0
		swell.add_point(Vector2(0.0, 0.5))
		swell.add_point(Vector2(1.0, 1.8))
		var swell_tex := CurveTexture.new()
		swell_tex.curve = swell
		pm.scale_curve = swell_tex
	if s["blend"] == "add" or s["attach"] == "ball" or s.get("grow", false):
		pm.alpha_curve = fade_tex
	var kind := look(id)
	if kind == "puff":
		pm.damping_min = 0.6
		pm.damping_max = 1.8
		pm.angle_min = 0.0
		pm.angle_max = 360.0
		if not s.has("spin"):
			pm.angular_velocity_min = -40.0
			pm.angular_velocity_max = 40.0
		if s.get("grow", false) or s["attach"] == "persist":
			pm.turbulence_enabled = true
			pm.turbulence_noise_strength = 0.6
			pm.turbulence_noise_scale = 3.0
			pm.turbulence_influence_min = 0.05
			pm.turbulence_influence_max = 0.15
	elif kind == "streak":
		pm.damping_min = 2.0
		pm.damping_max = 5.0
	elif kind == "glow" or kind == "bead":
		pm.angle_min = 0.0
		pm.angle_max = 360.0
	_meshes[pm_key] = pm
	return pm


static func build(id: String) -> GPUParticles3D:
	var s := spec(id)
	var kind := look(id)
	var mesh := look_mesh(kind, s["size"], s["blend"])
	if mesh is PrimitiveMesh:
		mesh.material = _material(id)
	else:
		mesh.surface_set_material(0, _material(id))
	var p := GPUParticles3D.new()
	p.process_material = _process_material(id)
	p.draw_pass_1 = mesh
	p.set_meta("fx_look", kind)
	p.set_instance_shader_parameter("fx_style", style_of(id))
	if kind == "puff" or kind == "bead" or kind == "star":
		p.draw_order = GPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	p.amount = int(s["max"])
	p.lifetime = s["life"]
	p.one_shot = s["attach"] == "world"
	p.explosiveness = s.get("explosive", 1.0) if p.one_shot else 0.0
	p.local_coords = s.get("local", false)
	p.emitting = false
	p.preprocess = float(s["life"]) if s.get("warm", false) else 0.0
	p.use_fixed_seed = true
	p.seed = SEED
	p.visibility_aabb = AABB(Vector3(-8, -4, -8), Vector3(16, 10, 16))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visible = false
	if p.one_shot:
		p.finished.connect(func():
			if is_instance_valid(p) and not p.emitting:
				p.visible = false)
	p.name = "Fx_%s" % id
	return p


static func fire(p: GPUParticles3D, id: String, kind: String, count: int, at: Vector3, tint := Color.TRANSPARENT, toward := Vector3.ZERO, style := -1.0, near_left := 0.0) -> void:
	if not p.visible:
		p.visible = true
	p.amount_ratio = clampf(float(count) / float(p.amount), 0.0, 1.0)
	if look(id) == "front":
		# A share of the particles is drawn by lot, and the ring must not be the one left out.
		p.set_instance_shader_parameter("grit", p.amount_ratio)
		p.amount_ratio = 1.0
	if toward.length() > 0.01 and spec(id).get("forward", false):
		p.global_transform = Transform3D(Basis.looking_at(toward.normalized(), Vector3.UP), at)
	else:
		p.global_transform = Transform3D(Basis.IDENTITY, at)
	place(p, at)
	p.set_instance_shader_parameter("tint", tint if tint.a > 0.0 else colour(id, kind))
	p.set_instance_shader_parameter("fx_style", style if style >= 0.0 else style_of(id))
	if spec(id).get("lens", false) and look(id) != "streak":
		p.set_instance_shader_parameter("near_left", near_left)
	set_heat(p, look(id))
	p.restart()
	p.emitting = true


## Moves an effect that has just been fired, with the ring it may have.
static func place(p: GPUParticles3D, at: Vector3) -> void:
	p.global_position = at
	if p.get_meta("fx_look", "") == "front":
		p.set_instance_shader_parameter("middle", at)
		p.set_instance_shader_parameter("ground", _ground_at(p, at))


# Which way the ground round this place faces. Level where nothing is under it, or where it is as steep as a wall. Where one
# side stands on a pipe or over a ledge, the flatter side counts.
static func _ground_at(p: GPUParticles3D, at: Vector3) -> Vector3:
	if not p.is_inside_tree():
		return Vector3.UP
	var space := p.get_world_3d().direct_space_state
	var here := _floor_under(space, at)
	if is_nan(here):
		return Vector3.UP
	var faces := Vector3.UP
	for side: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
		var on := _floor_under(space, at + side * GROUND_ROUND_M) - here
		var off := here - _floor_under(space, at - side * GROUND_ROUND_M)
		var rise := (on + off) * 0.5
		if is_nan(rise) or absf(on - off) > GROUND_ROUGH_M:
			rise = off if is_nan(on) or absf(off) < absf(on) else on
		faces -= side * (0.0 if is_nan(rise) else rise / GROUND_ROUND_M)
	faces = faces.normalized()
	return faces if faces.y > GROUND_FACES_UP else Vector3.UP


static func _floor_under(space: PhysicsDirectSpaceState3D, at: Vector3) -> float:
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * GROUND_LOOKS_M, at + Vector3.DOWN * GROUND_LOOKS_M, 1))
	return hit.position.y if not hit.is_empty() else NAN


static func burst(parent: Node, id: String, at: Vector3, count := -1, tint := Color.TRANSPARENT, toward := Vector3.ZERO, isolate := false) -> GPUParticles3D:
	if parent == null or not parent.is_inside_tree():
		return null
	var pools: Dictionary = parent.get_meta("_fx_burst_pools") if parent.has_meta("_fx_burst_pools") else {}
	var entry: Dictionary = pools.get(id, {})
	if entry.is_empty():
		var list: Array = []
		for _i in BURST_POOL_CAP:
			var inst := build(id)
			inst.one_shot = true
			inst.explosiveness = float(spec(id).get("explosive", 1.0))
			inst.top_level = isolate
			parent.add_child(inst)
			list.append(inst)
		entry = {"list": list, "next": 0}
		pools[id] = entry
		parent.set_meta("_fx_burst_pools", pools)
	var list: Array = entry["list"]
	var idx: int = int(entry["next"]) % list.size()
	var raw = list[idx]
	var p: GPUParticles3D = raw as GPUParticles3D if is_instance_valid(raw) else null
	if p == null or not p.is_inside_tree():
		p = build(id)
		p.one_shot = true
		p.explosiveness = float(spec(id).get("explosive", 1.0))
		parent.add_child(p)
		list[idx] = p
	entry["next"] = (idx + 1) % list.size()
	p.top_level = isolate
	var n := count if count > 0 else int(spec(id)["max"])
	fire(p, id, "", n, at, tint, toward)
	return p
