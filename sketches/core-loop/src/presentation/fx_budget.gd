extends RefCounted

const Specs := preload("res://src/presentation/world_fx/world_fx_specs.gd")
const Kit := preload("res://src/presentation/world_fx/world_fx_kit.gd")
const WorldFx := preload("res://src/presentation/world_fx/world_fx.gd")
const FxLibrary := preload("res://src/presentation/fx_library.gd")
const Vfx := preload("res://src/presentation/vfx.gd")
const PlayerFx := preload("res://src/presentation/player_fx.gd")

const ROWS := {
	"world_air": {"unit": "particles", "owner": "res://src/presentation/world_fx/world_fx_specs.gd",
		"const": "AMBIENT_CEILING", "worlds": "all", "what": "a world's ambient air plus its worst overlay"},
	"anchors": {"unit": "particles", "owner": "res://src/presentation/world_fx/world_fx_specs.gd",
		"const": "ANCHOR_CEILING", "worlds": "all", "what": "the six costliest anchored sets standing together"},
	"hits_and_kills": {"unit": "particles", "owner": "res://src/presentation/fx_library.gd",
		"const": "CEILING", "worlds": "all", "what": "the player's hit, crit, kill and ball pools (owner vfx)"},
	"impact_spray": {"unit": "draws", "owner": "res://src/presentation/impact_spray.gd",
		"const": "POOL", "worlds": "all", "what": "one MultiMesh of flying chips and sparks per heavy impact"},
	"pickup_flight": {"unit": "draws", "owner": "res://src/presentation/pickup_flight.gd",
		"const": "DRAWS", "worlds": "all", "what": "torn steel scrap and brass cogs flying back to the ball"},
	"machines": {"unit": "particles", "owner": "res://src/presentation/fx_library.gd",
		"const": "MACHINE_CEILING", "worlds": "all", "what": "what enemies and bosses throw off (owner machine)"},
	"dig_pools": {"unit": "particles", "owner": "res://src/presentation/fx_library.gd",
		"read": "library_owner", "worlds": "dig", "what": "dig_fx.gd's own library pools"},
	"highdraft_pools": {"unit": "particles", "owner": "res://src/presentation/fx_library.gd",
		"read": "library_owner", "worlds": "highdraft", "what": "highdraft_fx.gd's own library pools"},
	"heavy_dust": {"unit": "particles", "owner": "res://src/presentation/fx_library.gd",
		"read": "library_owner", "pools": "heavy", "worlds": "all", "what": "dust off a thing too heavy for the ball (heavy_knock.gd)"},
	"player_layer": {"unit": "particles", "owner": "res://src/presentation/player_fx.gd",
		"read": "player_ceiling", "worlds": "all", "what": "the player's flecks, embers, carve sparks, growth columns and boons"},
	"kill_bursts": {"unit": "particles", "owner": "res://src/presentation/vfx.gd",
		"read": "vfx_bursts", "worlds": "all", "what": "kill pop, debris, dust and part fountains (Vfx.BURSTS)"},
	"sparkles": {"unit": "particles", "owner": "res://src/presentation/vfx.gd",
		"read": "sparkles", "worlds": "all", "what": "scrap sparkles: SPARKLE_POOL emitters of up to SPARKLE_MAX each"},
	"hook_bursts": {"unit": "particles", "owner": "res://src/presentation/world_fx/world_fx.gd",
		"read": "hook_bursts", "worlds": "all", "what": "world hook bursts (splash, relay, secret): BURST_POOL per effect"},
	"glyphs": {"unit": "nodes", "owner": "res://src/presentation/vfx.gd",
		"const": "POOL", "worlds": "all", "what": "event glyphs: rings, stars, bursts, squares"},
	"player_words": {"unit": "nodes", "owner": "res://src/presentation/player_fx.gd",
		"const": "WORD_POOL", "worlds": "all", "what": "the player's sound words"},
	"machine_words": {"unit": "nodes", "owner": "res://src/presentation/machine_fx.gd",
		"const": "WORD_POOL", "worlds": "all", "what": "KRNK, EJECT and the other machine words"},
	"landmark_beam": {"unit": "draws", "owner": "res://src/presentation/landmark_beam.gd",
		"read": "beam_layers", "worlds": "all", "what": "the ancient beam's core and veil cylinders"},
	"water_mist": {"unit": "draws", "owner": "res://src/presentation/spillway_scenery.gd",
		"read": "one", "worlds": "water", "what": "the falls' mist cards, batched into one mesh per scenery build"},
	"sable_charge": {"unit": "particles", "owner": "res://src/presentation/charge_halo.gd",
		"const": "SPARKS", "more": {"draws": "DRAWS"}, "worlds": "all",
		"what": "Sable's charge sparks; the halo is DRAWS (owner player_fx)"},
	"rivet_fire": {"unit": "draws", "owner": "res://src/presentation/player_fx.gd",
		"const": "RIVET_DRAWS", "more": {"nodes": "CASINGS"}, "worlds": "all",
		"what": "Rivet's muzzle flashes and spent casings, one MultiMesh each; CASINGS alive at most"},
	"thermal_column": {"unit": "draws", "owner": "res://src/presentation/highdraft_fx.gd",
		"read": "thermal_views", "worlds": "highdraft", "per": "thermal column", "what": "a thermal's motes and streaks multimeshes"},
	"weapon_eject": {"unit": "draws", "owner": "res://src/presentation/weapon_eject_fx.gd",
		"const": "DRAWS", "more": {"nodes": "POOL_TOTAL"}, "worlds": "all",
		"what": "pooled weapon casings, copper spark beads, chads, and scrap shards"},
}

const BEAM_LAYERS := 2
const SPARKLE_MAX := 20
const THERMAL_VIEWS := 2


static func ceiling(id: String) -> int:
	var row: Dictionary = ROWS[id]
	if row.has("const"):
		return int((load(row.owner) as GDScript).get_script_constant_map()[row.const])
	match String(row.read):
		"library_owner":
			return FxLibrary.ceiling(String(row.get("pools", row.worlds)))
		"player_ceiling":
			return PlayerFx.ceiling()
		"vfx_bursts":
			var n := 0
			for kind in Vfx.BURSTS:
				n += int(Vfx.BURSTS[kind].pool) * int(Vfx.BURSTS[kind].max)
			return n
		"sparkles":
			return Vfx.SPARKLE_POOL * SPARKLE_MAX
		"hook_bursts":
			var n := 0
			for hook in Specs.HOOKS:
				for fx_id in Specs.HOOKS[hook].effects:
					n += WorldFx.pool_of(fx_id) * int(Specs.SPECS[fx_id]["max"])
			return n
		"thermal_views":
			return THERMAL_VIEWS
		"beam_layers":
			return BEAM_LAYERS
		"one":
			return 1
	return 0


static func ceilings(id: String) -> Dictionary:
	var row: Dictionary = ROWS[id]
	var out := {String(row.unit): ceiling(id)}
	var map: Dictionary = (load(row.owner) as GDScript).get_script_constant_map() if row.has("more") else {}
	for unit in row.get("more", {}):
		out[unit] = int(out.get(unit, 0)) + int(map[row.more[unit]])
	return out


static func in_world(id: String, world: int) -> bool:
	var scope := String(ROWS[id].worlds)
	match scope:
		"all":
			return true
		"water":
			return world in WorldFx.WAKE_WORLDS
	return String(Specs.world_sets().get(world, "")) == scope


static func worst_case(world: int) -> Dictionary:
	var out := {"particles": 0, "nodes": 0, "draws": 0}
	for id in ROWS:
		if in_world(id, world) and not ROWS[id].has("per"):
			var cost := ceilings(id)
			for unit in cost:
				out[unit] += int(cost[unit])
	return out


static func per_thing(world: int) -> Dictionary:
	var out := {}
	for id in ROWS:
		if in_world(id, world) and ROWS[id].has("per"):
			out[id] = "%d %s per %s" % [ceiling(id), ROWS[id].unit, ROWS[id].per]
	return out
