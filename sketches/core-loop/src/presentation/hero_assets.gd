extends Node

const LoosePaint := preload("res://src/core/loose_paint.gd")
const BackgroundLoads := preload("res://src/core/background_loads.gd")
const SeatedPose := preload("res://src/presentation/seated_pose.gd")
const InstanceBuffer := preload("res://src/core/instance_buffer.gd")
const LineView := preload("res://src/presentation/line_view.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const CarrierBank := preload("res://src/presentation/carrier_bank.gd")
const Palette := preload("res://src/core/palette.gd")
const SignalLifetime := preload("res://src/core/signal_lifetime.gd")
const ClassDef := preload("res://src/core/class_def.gd")
const CoreDischarge := preload("res://src/combat/core_discharge.gd")
const OpenSpillShader := preload("res://src/presentation/open_spill.gdshader")
const OpenBeaconShader := preload("res://src/presentation/open_beacon.gdshader")
const WardenLook := preload("res://src/combat/warden_look.gd")
const WardenKit := preload("res://src/combat/warden_kit.gd")
const WARDEN_BASE := "res://assets/models/warden_clamp_base.glb"
const WARDEN_KITS := {"reactor": "reactor", "swarm": "hive", "mind": "mind"}
const WARDEN_MANTLES := {
	2: {"family": "reactor", "path": "res://assets/models/warden_mantle_meltdown.glb"},
	4: {"family": "swarm", "path": "res://assets/models/warden_mantle_brood.glb"},
	5: {"family": "mind", "path": "res://assets/models/warden_mantle_hand.glb"},
	6: {"family": "mind", "path": "res://assets/models/warden_mantle_choir.glb"},
}
const HordeCover := preload("res://src/combat/horde_cover.gd")
const PaintKeep := preload("res://src/core/paint_keep.gd")
const WardenIron := preload("res://src/presentation/warden_iron.gd")
const WardenWreck := preload("res://src/presentation/warden_wreck.gd")
const WARDEN_ENAMEL := Color("a4b2bc")
const WARDEN_GLOW := {"meltdown": Color("ff5620"), "brood": WardenIron.ZINC_LAMP}
const WARDEN_PORCELAIN := {"mind": Color("fff1d0")}
const LAMP_OUT := 0.04
# While open, light drains from secondary seams into the opened part (warm cream, constant size, faster pulse near close).
const WARDEN_OPEN_DRAIN := 0.04
const WARDEN_OPEN_EMIT_LO := 1.15
const WARDEN_OPEN_EMIT_HI := 1.55
const WARDEN_OPEN_SPILL_EMIT := 0.95
const WARDEN_OPEN_SPOT_EMIT := 1.45
const WARDEN_OPEN_LAMP_RADIUS_M := 2.0
const WARDEN_OPEN_IRON_TOP_BAND := 0.22
const WARDEN_OPEN_PULSE_SLOW_HZ := 2.4
const WARDEN_OPEN_PULSE_FAST_HZ := 9.0
const WARDEN_BODIES := {
	"reactor": {"body": "res://assets/models/warden_reactor.glb", "kits": [], "point": "WeakPoint",
		"open_node": "WeakPoint",
		"open_spill_nodes": ["CageL", "CageR", "Hardpoint", "StackGlow0", "StackGlow1", "StackGlow2"],
		"mount_parts": {"dam_face": ["GateL", "GateR"], "flume": ["PourLip"]}},
	"swarm": {"body": "res://assets/models/warden_swarm.glb", "kits": ["res://assets/models/warden_swarm_kit_drones.glb"],
		"point": "WeakPoint", "hang": "Suspension", "grips": ["Grip0", "Grip1", "Grip2"],
		"shed_rings": ["Ring5", "Ring4", "Ring3", "Ring2"],
		"open_spot_radius": 2.0, "open_spill_nodes": ["SwarmHive"], "open_beacon_radius": 1.55},
	"mind": {"body": "res://assets/models/warden_mind.glb", "kits": [], "point": "WeakPoint",
		"open_slot": "ancient_light_lens", "open_emit": [1.95, 2.45]},
}
const WARDEN_BODY_BLENDS := {
	"reactor": {"idle": 1.0, "pulse_warn": 0.5, "pulse": 0.1, "active": 0.5, "chunk_lost": 0.8, "chunk_lost_1": 0.8,
		"chunk_lost_2": 0.8, "chunk_lost_3": 0.8, "shrug": 0.2, "gates_open": 0.3, "pour": 0.3, "final_quiet": 2.0},
	"swarm": {"idle": 1.0, "pulse": 0.1, "active": 0.5, "hoist_ride": 0.3, "snip": 0.2, "stagger_open": 0.5,
		"chunk_shed": 0.8, "brood_dark": 0.5, "break": 2.0},
	"mind": {"idle": 1.0, "pulse_warn": 0.5, "pulse": 0.1, "active": 0.5, "chunk_lost": 0.8, "chunk_lost_ring": 0.8,
		"chunk_lost_middle": 0.8, "chunk_lost_index": 0.8, "shrug": 0.2, "grip_falter": 0.5, "takeoff": 0.3,
		"glide": 0.3, "land": 0.2, "knocked_down": 0.2, "final_quiet": 2.0},
}
const WARDEN_BODY_CHARGE := {"reactor": "pulse_warn", "swarm": "pulse", "mind": "pulse_warn"}
const WARDEN_BODY_FINAL := {"reactor": "final_quiet", "swarm": "break", "mind": "final_quiet"}
const FALLEN_GRAVITY := 18.0
const FALLEN_DUST_S := 2.0
# The dust stands thickest this long after it rises. The body goes then.
const FALLEN_DUST_THICK_S := 0.4
const FALLEN_DUST_PUFFS := 48
# The hive bursts at the last hit and his lamps go out one after another, from the crown down, while he
# tips over sideways, so that he lies across the player's view. His clip stops while the hull still holds, so he lies there as one wreck.
const HIVE_BURST_BLEND_S := 0.12
const HIVE_BURST_UNTIL_S := 0.7
# Of the cells he still wears every so many tears off, and no more than so many.
const HIVE_TEARS_EVERY := 4
const HIVE_TEARS_MOST := 9
const HIVE_SOCKET := Vector3(0.94, 0.45, 0.94)
const HIVE_LAMPS_OUT_S := 1.5
# The drones round him drop once his clip has stopped, and are gone within this time.
const HIVE_DRONES_GONE_S := 0.45
const HIVE_TIP_S := 0.7
const HIVE_TIP := 1.45
# Where his fight gives him a resting place, the blow carries him there in this time.
const HIVE_THROWN_S := 1.0
# The last blow heats his armour, and the clock that cools it goes with him, so the wreck cools here. His
# own paint is so near to black that he would be a hole without that heat: the wreck is dull ash all over,
# and the light that is there gives him his shape and one lit edge.
const HIVE_ASH := Color("4a4340")
const HIVE_POD_DULL := 0.75
# So deep the lying hull is in the floor. His box is wider than his round side.
const HIVE_SUNK_M := 0.7
# A little longer than his last clip, which lasts 3 s.
const HIVE_LIES_OVER_S := 3.1
# He is whole from this far off the lens and gone at the nearer distance, so he never fills the picture.
const HIVE_LENS_M := Vector2(7.0, 11.0)
const WARDEN_REACTOR_PULSE_EXTRA := {"dam_face": "gates_open", "flume": "pour"}
const MIND_CHUNK_FINGERS := [
	{"clip": "chunk_lost", "seam": "ancient_light_seam3"},
	{"clip": "chunk_lost_ring", "seam": "ancient_light_seam2"},
	{"clip": "chunk_lost_middle", "seam": "ancient_light_seam1"},
	{"clip": "chunk_lost_index", "seam": "ancient_light_seam0"},
]
const MIND_LENS_BONES := ["Lens", "LensIris", "SmallLens0", "SmallLens1", "SmallLens2", "SmallLens3", "SmallLens4"]
const MIND_FLIGHT_CLIPS := ["takeoff", "glide", "land", "knocked_down"]
const MANTLE_MOUNTS := {
	"MountBody": "Body", "MountVent0": "Vent0", "MountVent1": "Vent1", "MountVent2": "Vent2",
	"MountArmL": "ArmL", "MountArmR": "ArmR",
}

const EventKinds := preload("res://src/core/event_kinds.gd")
const Accretion := preload("res://src/build/accretion.gd")
const Bolts := preload("res://src/combat/bolts.gd")
const FlashGuard := preload("res://src/core/flash_guard.gd")
const RewardGates := preload("res://src/build/reward_gates.gd")
const ScrapField := preload("res://src/build/scrap_field.gd")
const PilotReactions := preload("res://src/presentation/pilot_reactions.gd")
const PilotAntics := preload("res://src/presentation/pilot_antics.gd")
const MotionPrefs := preload("res://src/core/motion_prefs.gd")
const MechaMotion := preload("res://src/presentation/mecha_motion.gd")
const BallLooks := preload("res://src/presentation/ball_looks.gd")
const InkOutline := preload("res://src/presentation/ink_outline.gd")
const PilotGlance := preload("res://src/presentation/pilot_glance.gd")
const WeaponRigFx := preload("res://src/presentation/weapon_rig_fx.gd")
const PilotGearKit := preload("res://src/presentation/pilot_gear_kit.gd")
const COCKPIT_CONTROLS := {"yoke": "YokeRig", "gauges": "GaugeCluster", "throttle": "ThrottleLever", "pedal_l": "PedalL", "pedal_r": "PedalR"}
const PropMeshes := preload("res://src/core/craft_prop_meshes.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const REST_LIBRARY := "runtime"
const REST_CLIP := "runtime/rest_pose"
const REST_LENGTH := 0.5
const INTERRUPT_BLEND := 0.05
const PILOT_TABLES := "res://src/presentation/clips/%s.json"
const MECHA_PEDAL_EVENTS := {"dashed": 1, "boosted": 1, "blink_used": 2, "sprint_started": 1, "rocket_jumped": 2}
const Cosmetics := preload("res://src/core/cosmetics.gd")
const CosmeticWear := preload("res://src/core/cosmetic_wear.gd")
const CosmeticPresentation := preload("res://src/presentation/cosmetic_presentation.gd")
const CraftBall := preload("res://src/presentation/craft_ball.gd")
const ShellRelief := preload("res://src/presentation/shell_relief.gd")
const RollGlass := preload("res://src/presentation/roll_glass.gd")
const PILOTS := {
	"runner_gunner": "res://assets/models/pilot_rivet_anim.glb",
	"pylon_engineer": "res://assets/models/pilot_sable_anim.glb",
	"demolitions_caster": "res://assets/models/pilot_kest_anim.glb",
	"tarn": "res://assets/models/pilot_tarn_anim.glb",
	"tally": "res://assets/models/pilot_tally_anim.glb",
	"remembered_cannon": "res://assets/models/pilot_cannon_anim.glb",
	"line_splicer": "res://assets/models/pilot_patch_anim.glb",
}


const SHELLS := {
	"pylon_engineer": "res://assets/models/world_one/shell_sable.glb",
	"runner_gunner": "res://assets/models/world_one/shell_rivet.glb",
	"demolitions_caster": "res://assets/models/world_one/shell_kest.glb",
	"tarn": "res://assets/models/world_one/shell_tarn.glb",
	"tally": "res://assets/models/world_one/shell_tally.glb",
	"remembered_cannon": "res://assets/models/world_one/shell_cannon.glb",
	"line_splicer": "res://assets/models/world_one/shell_patch.glb",
}
const WEAPONS := {
	"runner_gunner": "res://assets/models/world_one/rivet_revolvers.glb",
	"demolitions_caster": "res://assets/models/world_one/kest_clacker.glb",
}
const COCKPIT_WEAPONS := ["demolitions_caster"]
const WEAPON_NODE := "Weapon"
const DEFAULT_CLASS := "pylon_engineer"
const CHUNKS_PATH := "res://assets/models/chunks.glb"
const GATE_PATH := "res://assets/models/reward_gate.glb"
const CHUNK_BANDS := [[12, "small"], [24, "medium"], [Accretion.MAX_CHUNKS, "large"]]
const MAX_ACCRETION_MESHES := 24
const TUCK_FROM := -0.15
const TUCK_GONE := 0.30
const POD_TURN_RATE := 10.0
const GLANCE_STILL_SPEED := 0.6
const POD_TURN_SPEED := 1.5
const VANE_RATE := 8.0
const WEAPON_RING_RATE := 14.0
const BANK_RATE := 8.0
const BRACKET_PARTS := ["CoilMast", "Exhaust_L", "Exhaust_R", "VaneL", "VaneR", "ClawPivot_L", "ClawPivot_R",
	"ClawTip_L", "ClawTip_R", "ClawLower_L", "ClawLower_R", "ClawUpper_L", "ClawUpper_R", "Flywheel_L",
	"Flywheel_R", "FlywheelAxis_L", "FlywheelAxis_R", "SplitExit_L", "SplitExit_R", "RushContact",
	"SplitPorts", "PortHoods", "SpoolKit", "DrumBrackets", "DrumHoods", "HeavyDrums", "ClawHooks"]
const AIR_CUE_ROW := "shell_air_shift"
const AIR_CUE_SECONDS := 0.45
const AIR_CUE_RISE := [0.9, 1.9]
const AIR_CUE_RETURN := [1.9, 0.9]
const AIR_CUE_RADIUS := 0.62
const AIR_CUE_NAME := "AirCue"

const PAINT_TAKE := 0.6
const PAINT_LIFT := 1.2
const PAINT_SHADER := """shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform vec4 paint_tint : source_color = vec4(1.0);
uniform vec4 lift : source_color = vec4(1.0);
uniform float paint_take = 0.0;
uniform sampler2D plate_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 local_pos;
varying vec3 local_normal;
void vertex() {
	local_pos = VERTEX;
	local_normal = NORMAL;
}
vec3 plate_sample(vec3 pos, vec3 normal) {
	vec3 weights = abs(normalize(normal));
	weights /= max(weights.x + weights.y + weights.z, 0.001);
	vec3 p = pos / 1.5;
	return texture(plate_texture, p.yz).rgb * weights.x
		+ texture(plate_texture, p.xz).rgb * weights.y
		+ texture(plate_texture, p.xy).rgb * weights.z;
}
vec3 painted(vec3 vertex_color, float mask, vec3 pos, vec3 normal) {
	vec3 plate = plate_sample(pos, normal);
	float lum = dot(plate, vec3(0.299, 0.587, 0.114));
	float ink_seam = smoothstep(0.28, 0.56, lum);
	vec3 base = mix(vertex_color * lift.rgb, paint_tint.rgb, paint_take * step(0.05, mask));
	return base * plate * mix(0.76, 1.04, ink_seam);
}
"""

const SLOTS := {
	"paint": {"color": Color.WHITE, "vertex": true, "rough": 0.8},
	"bare_metal": {"color": Palette.SAND, "lighten": 0.25, "metal": 0.6, "rough": 0.45},
	"rubber": {"color": Palette.CHARCOAL, "rough": 0.95},
	"class_accent": {"from": "class", "emit": 0.5, "rough": 0.5},
	"field": {"color": Palette.ARC, "emit": 1.6, "rough": 0.4},
	"glass": {"color": Color.WHITE, "alpha": 0.10, "rough": 0.04},
	"pilot": {"color": Color.WHITE, "vertex": true, "rough": 0.9},
	"fleet_paint": {"color": Palette.RUST, "rough": 0.8},
	"requisition_tag": {"color": Palette.BRASS, "metal": 0.5, "rough": 0.4},
	"ancient_enamel": {"color": Color.WHITE, "vertex": true, "rough": 0.72},
	"ancient_light": {"color": Palette.ANCIENT, "emit": 2.4, "rough": 0.3},
	"ancient_light_seam0": {"color": Palette.ANCIENT, "emit": 2.4, "rough": 0.3},
	"ancient_light_seam1": {"color": Palette.ANCIENT, "emit": 2.4, "rough": 0.3},
	"ancient_light_seam2": {"color": Palette.ANCIENT, "emit": 2.4, "rough": 0.3},
	"ancient_light_seam3": {"color": Palette.ANCIENT, "emit": 2.4, "rough": 0.3},
	"ancient_light_thumb": {"color": Palette.ANCIENT, "emit": 2.4, "rough": 0.3},
	"ancient_light_knuckle": {"color": Palette.ANCIENT, "emit": 2.4, "rough": 0.3},
	"ancient_light_lens": {"color": Palette.ANCIENT, "emit": 2.4, "rough": 0.3},
	"copper": {"color": Palette.COPPER, "metal": 0.6, "rough": 0.4},
	"hydraulic": {"color": Color.WHITE, "vertex": true, "metal": 0.4, "rough": 0.35},
	"mantle_tool": {"color": Palette.HAZARD, "emit": 0.0, "rough": 0.5},
	"rarity": {"from": "rarity", "emit": 1.4, "rough": 0.5},
}

var ctx
var _prewarm_wait := -1
var _rig_warmed := false
var _rig_warmed_look := ""
var _rig_warm_wait := -1
var _rig_warm_tags: Array[String] = []
var _warden_stroke_state := {}
var _warden_loading := false
var _pilot_loading := {}
const WARDEN_STROKE_BUDGET_USEC := 2500
var profile = null
static var _paint_shaders := {}
var _materials := {}
var _scenes := {}
var _meshes := {}
var _players := {}
var _wardens := {}
# Finished bodies whose Warden is dead, by the same id.
var _fallen_wardens := {}
var _edge: OmniLight3D
var _warden_fragments: Array[MeshInstance3D] = []
var _mast := {}
var _tucked_batches: Array[ChunkBatch] = []
var _chunk_batch_templates := {}
var _cap_pending := {}
var _warned := {}
var _reaction_clock := 0.0
var _reaction_connections: Array = []
var _watched_hosts: Array = []
var _pilot_tables := {}
var _pressure := 0.0


static func topper_name(rarity: String) -> String:
	return "Topper_" + rarity


func setup(ctx_ref) -> void:
	ctx = ctx_ref
	if ctx != null and ctx.get("profile") != null:
		profile = ctx.get("profile")
	name = "HeroAssets"
	# Pilot events first: _connect_pilot_events skips when any reaction connection exists.
	_connect_pilot_events()
	if ctx != null:
		_disconnect_tree_fallback()
		_connect_target_hosts()
	_connect_shell_events()
	_prefetch_default_class_glbs()
	_prewarm_strokes_in_time()
	if ctx != null and ctx.player != null:
		attach_player(ctx.player)
		var roll: Node = ctx.player.roll_node() if ctx.player.has_method("roll_node") else null
		if roll != null:
			_watch_host_child(roll, _on_roll_child)
	if ctx != null and ctx.get("build") != null and ctx.build.has_signal("shell_air_changed"):
		ctx.build.shell_air_changed.connect(air_cue)
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if enemy.has_node("WardenLook") and enemy.has_method("look_node") and enemy.has_method("kit_node"):
			_dress_warden.call_deferred(enemy)
	if ctx != null:
		var cosmetics := CosmeticPresentation.new()
		add_child(cosmetics)
		cosmetics.setup(ctx, self)


func _enter_tree() -> void:
	if ctx != null:
		_disconnect_tree_fallback()
		_connect_target_hosts()
	elif not get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.connect(_on_node_added)


func _exit_tree() -> void:
	for connection in _reaction_connections:
		if is_instance_valid(connection.bus) and connection.bus.is_connected(connection.event, connection.callback):
			connection.bus.disconnect(connection.event, connection.callback)
	_reaction_connections.clear()
	_unwatch_hosts()
	_drop_hero_loads()
	_clear_warden_stroke_state()
	for rec in _players.values():
		var pilot = rec.get("pilot")
		if pilot != null and is_instance_valid(pilot):
			PilotReactions.reset_driver(pilot)
	for rec in _wardens.values():
		_restore_warden(rec)
	_wardens.clear()
	_clear_fallen_wardens()
	_cap_pending.clear()
	_restore_mast()
	_disconnect_tree_fallback()


func _disconnect_tree_fallback() -> void:
	var tree := get_tree()
	if tree != null and tree.node_added.is_connected(_on_node_added):
		tree.node_added.disconnect(_on_node_added)


func _watch_host_child(host: Node, cb: Callable) -> void:
	if host == null or not is_instance_valid(host):
		return
	if not host.child_entered_tree.is_connected(cb):
		host.child_entered_tree.connect(cb)
		_watched_hosts = _watched_hosts.filter(func(entry): return is_instance_valid(entry["node"]))
		_watched_hosts.append({"node": host, "cb": cb})


func _unwatch_hosts() -> void:
	for entry in _watched_hosts:
		var host = entry.get("node")
		var cb: Callable = entry.get("cb")
		if is_instance_valid(host) and host.child_entered_tree.is_connected(cb):
			host.child_entered_tree.disconnect(cb)
	_watched_hosts.clear()


func _connect_target_hosts() -> void:
	if ctx == null:
		return
	var bus = ctx.get("events")
	if bus != null:
		if bus.has_signal("enemy_spawned") and not bus.is_connected("enemy_spawned", _on_enemy_spawned):
			bus.connect("enemy_spawned", _on_enemy_spawned)
			_reaction_connections.append({"bus": bus, "event": "enemy_spawned", "callback": _on_enemy_spawned})
		if bus.has_signal("boss_arena_entered") and not bus.is_connected("boss_arena_entered", _watch_boss_arena):
			bus.connect("boss_arena_entered", _watch_boss_arena)
			_reaction_connections.append({"bus": bus, "event": "boss_arena_entered", "callback": _watch_boss_arena})
	var build_mod = ctx.get("build")
	if build_mod != null:
		var gates = build_mod.get("gates")
		if gates is Node:
			_watch_gates(gates as Node)
		var acc = build_mod.get("accretion")
		if acc is Node:
			_watch_accretion(acc as Node)
	var root_node = ctx.get("root")
	if root_node is Node:
		var root_n := root_node as Node
		_watch_host_child(root_n, _on_root_child)
		for child in root_n.get_children():
			_on_root_child(child)


func _on_enemy_spawned(enemy: Node, _kind: String) -> void:
	if enemy != null and is_instance_valid(enemy) and enemy.has_method("look_node") and enemy.has_method("kit_node"):
		_watch_warden(enemy)


func _watch_warden(enemy: Node) -> void:
	if enemy.has_node("WardenLook") or enemy.has_node("WardenKit"):
		_dress_warden.call_deferred(enemy)
	else:
		_watch_host_child(enemy, _on_warden_child)


func _on_warden_child(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	var parent := node.get_parent()
	if parent != null and (node.get_script() == WardenLook or node.get_script() == WardenKit) \
			and parent.has_method("look_node") and parent.has_method("kit_node"):
		_dress_warden.call_deferred(parent)


func _on_root_child(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node.has_method("look_node") and node.has_method("kit_node"):
		_watch_warden(node)
	elif node.get_script() == RewardGates:
		_watch_gates(node)
	elif node.name == &"SlagBowl" or node.has_method("ground_query"):
		_watch_host_child(node, _on_arena_child)
		for child in node.get_children():
			_on_arena_child(child)


func _watch_boss_arena() -> void:
	if ctx == null:
		return
	var boss_mod = ctx.get("boss") if "boss" in ctx else null
	if boss_mod == null:
		return
	var arena_node = boss_mod.get("arena")
	if arena_node is Node and is_instance_valid(arena_node):
		_watch_host_child(arena_node as Node, _on_arena_child)
		for child in (arena_node as Node).get_children():
			_on_arena_child(child)


func _on_arena_child(node: Node) -> void:
	if node != null and is_instance_valid(node) and node.get_script() == RewardGates:
		_watch_gates(node)


func _watch_gates(gates: Node) -> void:
	_watch_host_child(gates, _on_gate_child)
	for child in gates.get_children():
		_on_gate_child(child)


func _on_gate_child(node: Node) -> void:
	if node is Node3D and is_instance_valid(node):
		_dress_gate.call_deferred(node)


func _on_roll_child(node: Node) -> void:
	if node != null and is_instance_valid(node) and node.get_script() == Accretion:
		_watch_accretion(node)


func _watch_accretion(acc: Node) -> void:
	_watch_host_child(acc, _on_accretion_child)
	for child in acc.get_children():
		_on_accretion_child(child)


func _on_accretion_child(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node is MeshInstance3D:
		dress_chunk(node)
	else:
		_watch_host_child(node, _on_accretion_part_child)
		for grand in node.get_children():
			_on_accretion_part_child(grand)


func _on_accretion_part_child(node: Node) -> void:
	if not (node is MeshInstance3D) or not is_instance_valid(node):
		return
	var parent := node.get_parent()
	if parent == null:
		return
	var acc_node := parent.get_parent()
	if acc_node == null or acc_node.get_script() != Accretion:
		return
	if node.name == Accretion.CRAFTED_NODE:
		InkOutline.apply(node, "pilot")
	var aid := acc_node.get_instance_id()
	if not _cap_pending.has(aid):
		_cap_pending[aid] = true
		_cap_accretion_meshes.call_deferred(aid)


func _on_node_added(node: Node) -> void:
	var parent := node.get_parent()
	if parent == null:
		return
	if (node.get_script() == WardenLook or node.get_script() == WardenKit) and parent.has_method("look_node") and parent.has_method("kit_node"):
		_dress_warden.call_deferred(parent)
	elif node is MeshInstance3D and parent.get_script() == Accretion:
		dress_chunk(node)
	elif node is MeshInstance3D and parent.get_parent() != null \
			and parent.get_parent().get_script() == Accretion:
		if node.name == Accretion.CRAFTED_NODE:
			InkOutline.apply(node, "pilot")
		var acc_node := parent.get_parent()
		var aid := acc_node.get_instance_id()
		if not _cap_pending.has(aid):
			_cap_pending[aid] = true
			_cap_accretion_meshes.call_deferred(aid)
	elif node is Node3D and parent.get_script() == RewardGates:
		_dress_gate.call_deferred(node)


func material(slot: String, tint := Color.WHITE) -> Material:
	var key := "%s:%s" % [slot, tint.to_html()]
	if _materials.has(key):
		return _materials[key]
	if slot == "glass":
		var glass := ShaderMaterial.new()
		glass.shader = _paint_shader("glass", """shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
void fragment() {
	float edge = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 3.0);
	// Reflection lives at the edge: a rough, low-specular face-on lobe keeps the sun from
	// landing as a hotspot on the forehead, and the edge term carries the sky tint.
	ALBEDO = vec3(0.86, 0.94, 1.0);
	ALPHA = 0.05 + edge * 0.22;
	ROUGHNESS = 0.32;
	SPECULAR = 0.08 + edge * 0.5;
}
""")
		glass.resource_name = slot
		_materials[key] = glass
		return glass
	if slot == "paint" and tint != Color.WHITE:
		var painted := ShaderMaterial.new()
		painted.shader = _paint_shader("paint", PAINT_SHADER + """void fragment() {
	vec3 plate = plate_sample(local_pos, local_normal);
	float lum = dot(plate, vec3(0.299, 0.587, 0.114));
	ALBEDO = painted(COLOR.rgb, COLOR.a, local_pos, local_normal);
	ROUGHNESS = clamp(mix(0.92, 0.48, smoothstep(0.35, 0.85, lum)), 0.42, 0.94);
	METALLIC = smoothstep(0.76, 0.96, lum) * 0.28;
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	NORMAL = normalize(NORMAL - normalize(dx) * dFdx(lum) * 0.14 - normalize(dy) * dFdy(lum) * 0.14);
}
""")
		painted.resource_name = slot
		_paint_parameters(painted, tint)
		_materials[key] = painted
		return painted
	var spec: Dictionary = SLOTS[slot]
	var color: Color = tint if spec.has("from") else spec["color"]
	color = color.lerp(Color.WHITE, spec.get("lighten", 0.0))
	var mat := StandardMaterial3D.new()
	mat.resource_name = slot
	mat.albedo_color = Color(color, spec.get("alpha", 1.0))
	mat.vertex_color_use_as_albedo = spec.get("vertex", false)
	mat.roughness = spec.get("rough", 0.8)
	mat.metallic = spec.get("metal", 0.0)
	if slot == "ancient_enamel":
		Palette.apply_look_pbr(mat, "ancient-enamel-ceramic", 1.6, 0.78, true)
		Palette.enamel_wear(mat)
	if slot in ["paint", "pilot", "bare_metal", "fleet_paint", "copper", "requisition_tag"]:
		var map := ""
		var metres := 1.5
		var n_scale := 0.72
		match slot:
			"paint":
				map = "rusted-salvaged-plate"
				n_scale = 0.78
			"fleet_paint":
				map = "rusted-salvaged-plate-worn"
				n_scale = 0.88
			"bare_metal":
				map = "riveted-gyro-metal"
				metres = 0.85
				n_scale = 0.82
			"copper", "requisition_tag":
				map = "riveted-gyro-metal"
				metres = 0.75
				n_scale = 0.56
			"pilot":
				map = "pilot-illustrated-fabric"
				metres = 0.65
				n_scale = 0.48
		if map != "":
			Palette.apply_look_pbr(mat, map, metres, n_scale, true)
			if slot == "paint":
				mat.albedo_color = Color(PAINT_LIFT, PAINT_LIFT, PAINT_LIFT, mat.albedo_color.a)
	if spec.has("alpha"):
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.metallic_specular = 0.65
		mat.cull_mode = BaseMaterial3D.CULL_BACK
	if spec.get("emit", 0.0) > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = FlashGuard.emit(spec["emit"])
	_materials[key] = mat
	if slot.begins_with("ancient_light") or slot == "ancient_enamel":
		mat.get_rid()
	return mat


static func slot_of(mesh: Mesh, surface: int) -> String:
	var mat := mesh.surface_get_material(surface)
	return mat.resource_name if mat != null else ""


static func _swap_material(view: MeshInstance3D, surface: int, mat: Material) -> void:
	Palette.override_surface(view, surface, BallLooks.keep_window(view, surface, mat))


func paint(root: Node, tints: Dictionary) -> void:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node != root and BallLooks.is_occupant_root(node):
			continue
		stack.append_array(node.get_children())
		if node is MeshInstance3D:
			var mi := node as MeshInstance3D
			for i in mi.mesh.get_surface_count():
				if mi.get_active_material(i) != null and mi.mesh.surface_get_material(i) == null:
					continue
				var slot := slot_of(mi.mesh, i)
				if not SLOTS.has(slot):
					_warn_once(slot, "hero_assets: unknown material slot '%s'" % slot)
					continue
				var from: String = SLOTS[slot].get("from", "")
				if slot == "paint":
					from = "paint"
				Palette.override_surface(mi, i, material(slot, tints.get(from, Color.WHITE)))
				if slot == "glass":
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func hide_placeholder(mi: GeometryInstance3D) -> void:
	mi.layers = 0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func has_pilot_scene(pilot_id: String) -> bool:
	var path := String(PILOTS.get(pilot_id, ""))
	return path != "" and (_scenes.has(path) or ResourceLoader.has_cached(path))


func request_pilot_scene(pilot_id: String) -> void:
	var path := String(PILOTS.get(pilot_id, ""))
	if path.is_empty() or _scenes.has(path) or _pilot_loading.has(path) or AppShell.headless():
		return
	if ResourceLoader.exists(path):
		BackgroundLoads.request(path)
		_pilot_loading[path] = true


func poll_pilot_scene(pilot_id: String) -> bool:
	var path := String(PILOTS.get(pilot_id, ""))
	if path.is_empty() or _scenes.has(path):
		return true
	if not _pilot_loading.has(path):
		return true
	var status := BackgroundLoads.status(path)
	if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return false
	_pilot_loading.erase(path)
	if status == ResourceLoader.THREAD_LOAD_LOADED:
		_scenes[path] = BackgroundLoads.take(path) as PackedScene
	elif status == ResourceLoader.THREAD_LOAD_FAILED:
		BackgroundLoads.drop(path)
	return true


func _drop_hero_loads() -> void:
	if _warden_loading:
		_warden_loading = false
		BackgroundLoads.drop(WARDEN_BASE)
	for path: String in _pilot_loading.keys():
		BackgroundLoads.drop(path)
	_pilot_loading.clear()


func _clear_warden_stroke_state() -> void:
	if not _warden_stroke_state.is_empty():
		var cue = _warden_stroke_state.get("cue_owner")
		if cue != null and is_instance_valid(cue):
			cue.free()
		_warden_stroke_state.clear()


func _packed(path: String) -> PackedScene:
	if _pilot_loading.has(path):
		_pilot_loading.erase(path)
		_scenes[path] = BackgroundLoads.take(path) as PackedScene
	elif path == WARDEN_BASE and _warden_loading:
		_warden_loading = false
		_scenes[path] = BackgroundLoads.take(path) as PackedScene
	if not _scenes.has(path):
		_scenes[path] = load(path) as PackedScene if ResourceLoader.exists(path) else null
	return _scenes[path] as PackedScene


func _scene(path: String) -> Node:
	var packed := _packed(path)
	if packed == null:
		_warn_once("scene:" + path, "hero_assets: scene '%s' unavailable; keeping primitive fallback" % path)
		return null
	return packed.instantiate()


func mesh_named(path: String, node_name: String) -> Mesh:
	var key := path + "#" + node_name
	if not _meshes.has(key):
		var scene := _scene(path)
		if scene == null:
			return null
		var found := scene.find_child(node_name, true, false) as MeshInstance3D
		_meshes[key] = found.mesh if found != null else null
		scene.free()
	return _meshes[key]


func _warn_once(key: String, text: String) -> void:
	if not _warned.has(key):
		_warned[key] = true
		push_warning(text)


func attach_player(player: Node3D) -> void:
	var rolling := player.roll_node().get_parent() as MeshInstance3D
	_players[player.get_instance_id()] = {"player": player, "class": "", "core": null, "pod": null,
		"layers": rolling.layers, "shadow": rolling.cast_shadow}
	_fit(_players[player.get_instance_id()])
	for chunk in player.roll_node().get_children():
		if chunk.get_script() == Accretion:
			for child in chunk.get_children():
				if child is MeshInstance3D:
					dress_chunk(child)
			_cap_accretion_meshes(chunk.get_instance_id())


static func class_id(player: Node) -> String:
	var def = player.get("class_def")
	return def.id if def != null and SHELLS.has(def.id) else DEFAULT_CLASS


func paint_tint(pilot: String, paint_id: String) -> Variant:
	var row: Dictionary = Cosmetics.row(paint_id)
	var why := ""
	if paint_id == "":
		why = "no id"
	elif row.is_empty():
		why = "unknown id"
	elif row.get("slot", "") != "paint":
		why = "not a paint slot"
	elif row.get("pilot", "") != "" and row.get("pilot", "") != pilot:
		why = "belongs to another pilot"
	elif not row.has("tint"):
		why = "no tint"
	elif profile != null and not (row.get("starter", false) or profile.has_cosmetic(paint_id)):
		why = "not owned"
	if why != "":
		_warn_once("paint:" + paint_id, "hero_assets: paint '%s' ignored (%s)" % [paint_id, why])
		return null
	return row["tint"]


func _equipped_paint(id: String) -> String:
	return CosmeticWear.worn(profile, id, "paint")


func _equipped_variant(id: String) -> String:
	var worn := CosmeticWear.worn(profile, id, "shell")
	return String(Cosmetics.row(worn).get("asset", "")) if worn != "" else ""


func _worn_tints(player: Node, tint) -> Dictionary:
	var tints := {"class": player.class_color()}
	if tint != null:
		tints["paint"] = tint
	return tints


func fit_worn_into(ball: Node3D, panels: Node3D, player: Node, rec: Dictionary) -> Dictionary:
	var id := class_id(player)
	var paint_id := _equipped_paint(id)
	var tint = paint_tint(id, paint_id) if paint_id != "" else null
	var variant := _equipped_variant(id)
	var outfit := CosmeticWear.worn(profile, id, "outfit")
	var look := [id, variant, tint, outfit]
	if not rec.is_empty() and rec.get("worn") == look and is_instance_valid(rec.core):
		set_heft_class(rec, _run_heft_class(), false)
		_glow_rec(rec, _ready_glow)
		BallLooks.ride(ball_look(), panels)
		return rec
	for key in ["core", "pod"]:
		var old = rec.get(key)
		if old != null and is_instance_valid(old):
			old.get_parent().remove_child(old)
			old.queue_free()
	var tints := _worn_tints(player, tint)
	var shell := fit_shell_into(ball, id, variant, _run_heft_class(), tints)
	if shell.is_empty():
		return shell
	shell["worn"] = look
	var fitted := fit_pilot_into(shell.pod, id, player.class_color())
	if not fitted.is_empty():
		if outfit != "":
			fit_outfit(fitted.pilot, outfit, tints)
		var animator: AnimationPlayer = fitted.animator
		if PilotReactions.seat_idle(animator, fitted.pilot) != "":
			animator.pause()
	BallLooks.ride(ball_look(), panels)
	return shell


func _run_heft_class() -> int:
	var run = ctx.get("run") if ctx != null else null
	if run != null and run.has_method("heft_class"):
		return maxi(1, int(run.heft_class()))
	return 1


func _fit(rec: Dictionary) -> void:
	var player: Node3D = rec["player"]
	var id := class_id(player)
	var paint_id := _equipped_paint(id)
	var variant := _equipped_variant(id)
	if rec["class"] == id and rec.get("paint_id", "") == paint_id and rec.get("variant", "") == variant:
		return
	var tint = paint_tint(id, paint_id) if paint_id != "" else null
	if rec["class"] == id and rec.get("tint") == tint and rec.get("variant", "") == variant:
		rec["paint_id"] = paint_id
		return
	var old_pilot = rec.get("pilot")
	if old_pilot != null and is_instance_valid(old_pilot):
		PilotReactions.reset_driver(old_pilot)
	rec["pilot"] = null
	rec["morph_driver"] = null
	for key in ["core", "pod"]:
		var old = rec[key]
		if old != null and is_instance_valid(old):
			old.get_parent().remove_child(old)
			old.queue_free()
		rec[key] = null
	rec["animator"] = null
	rec["shell"] = {}
	rec["class"] = id
	rec["paint_id"] = paint_id
	rec["tint"] = tint
	rec["variant"] = variant
	var rolling := player.roll_node().get_parent() as MeshInstance3D
	rolling.layers = rec.layers
	rolling.cast_shadow = rec.shadow
	var tints := _worn_tints(player, tint)
	var shell := fit_shell_into(rolling, id, variant, _run_heft_class(), tints, player.pod_mount() if player.has_method("pod_mount") else player.juice_node())
	if shell.is_empty():
		return
	hide_placeholder(rolling)
	rec["shell"] = shell
	rec["core"] = shell.core
	rec["pod"] = shell.pod
	_fit_pilot(rec)
	if rec.get("pilot") != null and profile != null:
		var outfit := CosmeticWear.worn(profile, id, "outfit")
		if outfit != "":
			fit_outfit(rec.pilot, outfit, tints)


var _tuck_tick := 0
var _anim_accum := 0.016
var _anim_stagger_dt := 0.0
var _anim_stagger_due := false
var _anim_stagger_wait := 0.0
var _anim_aux_accum := 0.0
var _hero_last_pframe := -1


var _combat_cached = null


func _process(delta: float) -> void:
	if _prewarm_wait >= 0 or not _warden_stroke_state.is_empty() or _warden_loading:
		_step_prewarm()
	if _rig_warm_wait >= 0:
		_rig_warm_wait -= 1
		if _rig_warm_wait < 0:
			_warm_rig_for_env()
	elif not _rig_warm_tags.is_empty():
		_step_rig_warm()
	_reaction_clock += delta
	for key in _wardens:
		_update_warden(_wardens[key], delta)
	_step_fallen_wardens(delta)
	Bolts.reduce_flashes = FlashGuard.on
	ScrapField.reduce_flashes = FlashGuard.on
	if not is_instance_valid(_combat_cached):
		_combat_cached = ctx.get("spawner") if ctx != null else null
	var combat = _combat_cached
	var sh = combat.get("spatial_hash") if combat != null else null
	var horde_on: bool = sh != null and sh.size() > 24
	var run_anim := true
	var anim_dt := delta
	var ran_phys := false
	var phys_ticks := 0
	if horde_on:
		var pf := Engine.get_physics_frames()
		phys_ticks = pf - _hero_last_pframe
		ran_phys = phys_ticks != 0
		_hero_last_pframe = pf
		_anim_accum += delta
		var anim_interval := 0.095 if sh.size() > 48 else 0.064
		var force_mult := 2.4 if phys_ticks >= 2 else 1.5
		run_anim = (not ran_phys or _anim_accum >= anim_interval * force_mult) and _anim_accum >= anim_interval
		anim_dt = _anim_accum if run_anim else 0.0
		if run_anim:
			_anim_accum = 0.0
	else:
		_anim_accum = 0.016
		_anim_stagger_due = false
		_anim_stagger_wait = 0.0
		_anim_aux_accum = 0.0
	var run_steer := run_anim
	var run_steps := run_anim
	var step_dt := anim_dt
	if horde_on and sh.size() > 48:
		if run_anim:
			run_steps = false
			_anim_stagger_dt = anim_dt
			_anim_stagger_due = true
			_anim_stagger_wait = 0.0
		elif _anim_stagger_due:
			_anim_stagger_wait += delta
			if not ran_phys or _anim_stagger_wait >= (0.120 if phys_ticks >= 2 else 0.064):
				run_steps = true
				step_dt = _anim_stagger_dt
				_anim_stagger_due = false
				_anim_stagger_wait = 0.0
			else:
				run_steps = false
		else:
			run_steps = false
	if horde_on:
		_anim_aux_accum += delta
	var run_aux := run_anim if not horde_on else (((not ran_phys and (_tuck_tick & 15) == 1) or _anim_aux_accum >= 0.160) and not run_anim and not run_steps)
	if run_aux:
		_anim_aux_accum = 0.0
	if horde_on and (not ran_phys or run_steer or run_steps or run_aux):
		_tuck_tick += 1
	# The window follows every displayed frame, even when the horde skips pod animation.
	var look := ball_look()
	var dead_players: Array = []
	for key in _players:
		var rec: Dictionary = _players[key]
		var player = rec["player"]
		if not is_instance_valid(player):
			dead_players.append(key)
			continue
		if BallLooks.PLATED.has(look):
			BallLooks.ride(look, player.roll_node(), player.shown_position())
		if run_steer:
			_fit(rec)
			_steer_pod(rec, player, anim_dt)
		if run_steps:
			_step_mecha(rec, player, step_dt)
			_step_weapon_rig(rec, step_dt)
			_step_pilot_morphs(rec, step_dt)
	for key in dead_players:
		_players.erase(key)
	if run_aux:
		if horde_on or (_tuck_tick % 2) == 0:
			_tuck_chunks()
		if not horde_on:
			_tuck_tick += 1


func air_cue(_factor: float, rose: bool) -> Node3D:
	var row: Dictionary = EventKinds.ROWS.get(AIR_CUE_ROW, EventKinds.WORLD_ROWS.get(AIR_CUE_ROW, {}))
	var made: Node3D = null
	for rec in _players.values():
		var pod = rec["pod"]
		if pod == null or not is_instance_valid(pod):
			continue
		for old in pod.get_children():
			if old.name == AIR_CUE_NAME:
				pod.remove_child(old)
				old.queue_free()
		var ring := MeshInstance3D.new()
		ring.name = AIR_CUE_NAME
		ring.mesh = PropMeshes.air_cue_ring(AIR_CUE_RADIUS)
		var mat := StandardMaterial3D.new()
		var color: Color = row.get("color", Palette.AMBER)
		mat.albedo_color = color
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ring.material_override = mat
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.set_meta("rose", rose)
		ring.set_meta("shape", String(row.get("shape", "")))
		var span: Array = AIR_CUE_RISE if rose else AIR_CUE_RETURN
		ring.scale = Vector3.ONE * float(span[0])
		pod.add_child(ring)
		var tween := ring.create_tween()
		tween.set_parallel(true)
		tween.tween_property(ring, "scale", Vector3.ONE * float(span[1]), AIR_CUE_SECONDS).set_ease(Tween.EASE_OUT)
		tween.tween_property(mat, "albedo_color:a", 0.0, AIR_CUE_SECONDS).from(0.85)
		tween.chain().tween_callback(ring.queue_free)
		made = ring
	return made


func _steer_pod(rec: Dictionary, player, delta: float) -> void:
	var pod: Node3D = rec["pod"]
	if pod == null:
		return
	var v: Vector3 = player.state.velocity
	var flat := Vector2(v.x, v.z)
	if flat.length() > POD_TURN_SPEED:
		var want := atan2(-v.x, -v.z)
		pod.rotation.y = lerp_angle(pod.rotation.y, want, 1.0 - exp(-POD_TURN_RATE * delta))
	if rec.get("steer_pod") != pod:
		rec["steer_pod"] = pod
		rec["gyro"] = pod.get_node_or_null("Gyro") as Node3D
		rec["gyro_inner"] = (rec["gyro"] as Node3D).get_node_or_null("GyroInner") as Node3D if rec["gyro"] != null else null
		rec["weapon_ring"] = pod.get_node_or_null("WeaponRing") as Node3D
		rec["fairlead"] = pod.get_node_or_null("Fairlead") as Node3D
		rec["vane_l"] = pod.find_child("VaneL", true, false) as Node3D
		rec["vane_r"] = pod.find_child("VaneR", true, false) as Node3D
	var gyro: Node3D = rec.get("gyro")
	var core = rec["core"]
	if gyro != null and rec.get("gyro_inner") != null and core != null and is_instance_valid(core):
		counter_tilt(pod, gyro, core)
	elif gyro != null and v.length() > 0.01:
		gyro.rotate_object_local(Vector3.RIGHT, v.length() * delta / 0.98)
	var roll: Node = player.roll_node()
	var look := ball_look()
	if rec.get("lattice_core") != core or rec.get("lattice_roll") != roll or int(rec.get("lattice_children", -1)) != roll.get_child_count():
		rec["lattice_core"] = core
		rec["lattice_roll"] = roll
		rec["lattice_children"] = roll.get_child_count()
		sync_lattice(core, roll)
	if BallLooks.PLATED.has(look):
		var acc_node: Node = roll.get_node_or_null("Accretion")
		if acc_node != null and acc_node.get_child_count() != int(rec.get("cutaway_children", -1)):
			rec["cutaway_children"] = acc_node.get_child_count()
			_ensure_cutaway_rider_ink(acc_node, rec)
	var glance = rec.get("glance")
	if glance != null and is_instance_valid(glance) and ctx != null and ctx.get("camera") != null:
		glance.observe(_at_rest(rec, v.length()), ctx.camera.global_position, delta)
	var open := 1.0 if player.kit.gliding else 0.0
	var kest := {}
	if rec["class"] == "demolitions_caster" and ctx != null and ctx.spawner != null and ctx.spawner.get("ultimate") != null:
		kest = ctx.spawner.ultimate.kest_cage_state()
		open = float(kest["vent_angle"]) / (PI * 0.5)
	var vane_rate := 1.0 - exp(-VANE_RATE * delta)
	var vane_l: Node3D = rec.get("vane_l")
	if is_instance_valid(vane_l):
		vane_l.rotation.z = lerpf(vane_l.rotation.z, open * PI * 0.5, vane_rate)
	var vane_r: Node3D = rec.get("vane_r")
	if is_instance_valid(vane_r):
		vane_r.rotation.z = lerpf(vane_r.rotation.z, -open * PI * 0.5, vane_rate)
	if not kest.is_empty():
		var paint_tint: Color = rec.get("shell", {}).get("tints", {}).get("paint", Color.WHITE)
		apply_kest_state(pod, kest, paint_tint)
	steer_weapon_ring(pod, _aim_of(v), delta, rec.get("weapon_ring"))
	var kit = player.kit
	var carriage: Node3D = rec.get("fairlead")
	if not is_instance_valid(carriage):
		carriage = pod.get_node_or_null("Fairlead") as Node3D
		rec["fairlead"] = carriage
	var craft := pod.get_node_or_null(CraftBall.NODE_NAME)
	if craft != null:
		craft.lookout = ctx.get("spawner") if ctx != null else null
	steer_hook(pod, kit, get_parent().get("line_view") if get_parent() != null else null, delta, carriage)
	var face: Vector3 = player.state.get("contact_normal") if player.state.get("grounded") == true else Vector3.UP
	player.set_meta("carrier_bank", update_carrier_bank(pod, face, delta))


func apply_kest_state(pod: Node3D, state: Dictionary, paint_tint := Color.WHITE) -> void:
	var ring := (pod.get_meta("_kest_ring") as MeshInstance3D) if pod.has_meta("_kest_ring") else null
	if not is_instance_valid(ring):
		ring = pod.get_node_or_null("WeaponRing") as MeshInstance3D
		if ring != null:
			pod.set_meta("_kest_ring", ring)
			var p_idx := -1
			for i in ring.mesh.get_surface_count():
				if slot_of(ring.mesh, i) == "paint":
					p_idx = i
					break
			pod.set_meta("_kest_paint_idx", p_idx)
	if ring != null:
		var p_idx := int(pod.get_meta("_kest_paint_idx", -1))
		if p_idx >= 0 and (not pod.has_meta("_kest_tint") or pod.get_meta("_kest_tint") != paint_tint):
			pod.set_meta("_kest_tint", paint_tint)
			_swap_material(ring, p_idx, kest_band_material(paint_tint))
		var lit_count := int(state["lit_count"])
		if int(pod.get_meta("_kest_lit", -1)) != lit_count:
			pod.set_meta("_kest_lit", lit_count)
			ring.set_instance_shader_parameter("lit_count", lit_count)
		var heft_class := int(state["heft_class"])
		if int(pod.get_meta("_kest_heft", -1)) != heft_class:
			pod.set_meta("_kest_heft", heft_class)
			ring.set_instance_shader_parameter("heft_class", heft_class)
	var mortar := (pod.get_meta("_kest_mortar") as MeshInstance3D) if pod.has_meta("_kest_mortar") else null
	if not is_instance_valid(mortar):
		mortar = pod.get_node_or_null("WeaponRing/Mortar") as MeshInstance3D
		if mortar != null:
			pod.set_meta("_kest_mortar", mortar)
			var a_idx := -1
			for i in mortar.mesh.get_surface_count():
				if slot_of(mortar.mesh, i) == "class_accent":
					a_idx = i
					break
			pod.set_meta("_kest_accent_idx", a_idx)
	if mortar != null:
		if not mortar.has_meta("kest_rest"):
			mortar.set_meta("kest_rest", mortar.position)
		mortar.position = mortar.get_meta("kest_rest") + Vector3.BACK * float(state["mortar_recoil"])
		mortar.rotation.x = -float(state["mortar_pitch"])
		var a_idx := int(pod.get_meta("_kest_accent_idx", -1))
		var fuse_boost := bool(state["fuse_boost"])
		if a_idx >= 0 and (not pod.has_meta("_kest_boost") or pod.get_meta("_kest_boost") != fuse_boost):
			pod.set_meta("_kest_boost", fuse_boost)
			_swap_material(mortar, a_idx, kest_fuse_material(fuse_boost))
		var fuse_glow := float(state["fuse_glow"])
		if not is_equal_approx(float(pod.get_meta("_kest_glow", -1.0)), fuse_glow):
			pod.set_meta("_kest_glow", fuse_glow)
			mortar.set_instance_shader_parameter("fuse_glow", fuse_glow)
		var fuse_blink := bool(state["fuse_blink"])
		if not pod.has_meta("_kest_blink") or pod.get_meta("_kest_blink") != fuse_blink:
			pod.set_meta("_kest_blink", fuse_blink)
			mortar.set_instance_shader_parameter("fuse_loaded", fuse_blink)


func kest_band_material(tint: Color) -> ShaderMaterial:
	var key := "kest_bands:" + tint.to_html()
	if _materials.has(key):
		return _materials[key]
	var mat := ShaderMaterial.new()
	mat.shader = _paint_shader("kest_bands", PAINT_SHADER + """uniform vec4 class_color : source_color = vec4(1.0);
instance uniform int lit_count = 0;
instance uniform int heft_class = 1;
void fragment() {
	if (UV2.y > float(heft_class) + 0.1) { discard; }
	ALBEDO = painted(COLOR.rgb, COLOR.a, local_pos, local_normal);
	ROUGHNESS = 0.8;
	if (UV2.x > 0.5) {
		bool lit = UV2.x <= float(lit_count) + 0.1;
		ALBEDO *= lit ? 1.0 : 0.35;
		EMISSION = lit ? class_color.rgb * 0.5 : vec3(0.0);
	}
}
""")
	mat.resource_name = "kest_bands"
	_paint_parameters(mat, tint)
	mat.set_shader_parameter("class_color", ClassDef.KEST_COLOR)
	_materials[key] = mat
	return mat


static func reset_for_tests() -> void:
	_paint_shaders.clear()


# The deck, preview cards and the live pilot each own their materials.
# Their tint and emission values are uniforms on the same programs.
static func _paint_shader(use: String, code: String) -> Shader:
	if not _paint_shaders.has(use):
		var shader := Shader.new()
		shader.code = code
		_paint_shaders[use] = shader
	return _paint_shaders[use]


static func _paint_parameters(mat: ShaderMaterial, tint: Color) -> void:
	var lift := Color(PAINT_LIFT, PAINT_LIFT, PAINT_LIFT)
	mat.set_shader_parameter("paint_tint", Color(PAINT_LIFT * tint.r, PAINT_LIFT * tint.g, PAINT_LIFT * tint.b))
	mat.set_shader_parameter("lift", lift)
	mat.set_shader_parameter("paint_take", PAINT_TAKE if tint != Color.WHITE else 0.0)
	mat.set_shader_parameter("plate_texture", Palette.look_texture("rusted-salvaged-plate", true))


func kest_fuse_material(bright: bool) -> ShaderMaterial:
	var key := "kest_fuse_ready" if bright else "kest_fuse"
	if _materials.has(key):
		return _materials[key]
	var mat := ShaderMaterial.new()
	mat.shader = _paint_shader("kest_fuse", """shader_type spatial;
uniform vec4 class_color : source_color = vec4(1.0);
uniform float strength = 0.5;
instance uniform float fuse_glow = 0.2;
instance uniform bool fuse_loaded = false;
varying float tip_side;
void vertex() { tip_side = VERTEX.x; }
void fragment() {
	ALBEDO = class_color.rgb;
	ROUGHNESS = 0.5;
	float glow = fuse_loaded && tip_side < 0.0 ? 0.0 : fuse_glow;
	EMISSION = class_color.rgb * strength * glow;
}
""")
	mat.resource_name = key
	mat.set_shader_parameter("class_color", ClassDef.KEST_COLOR)
	mat.set_shader_parameter("strength", READY_EMIT if bright else 0.5)
	_materials[key] = mat
	return mat


static func counter_tilt(pod: Node3D, gyro: Node3D, core: Node3D) -> void:
	if not pod.is_inside_tree() or not gyro.is_inside_tree() or not core.is_inside_tree():
		return
	var rel := (pod.global_basis.orthonormalized().inverse() * core.global_basis.orthonormalized()).get_euler(EULER_ORDER_XYZ)
	gyro.rotation = Vector3(rel.x, 0.0, 0.0)
	(gyro.get_node("GyroInner") as Node3D).rotation = Vector3(0.0, rel.y, 0.0)


static func sync_lattice(core, roll: Node) -> void:
	var on: bool = core != null and is_instance_valid(core) and core.has_node("Hub_00")
	for child in roll.get_children():
		if child.get_script() == Accretion and child.lattice != on:
			child.set_lattice(on)


func _aim_of(velocity: Vector3) -> Vector3:
	if ctx != null and ctx.get("camera") != null:
		return ctx.aim_forward()
	return velocity


# The ring that carries the weapon and turns with the aim; null until the shell is on.
func weapon_ring_of(player: Node) -> Node3D:
	var ring = shell_of(player).get("weapon_ring")
	return ring if is_instance_valid(ring) else null


func steer_weapon_ring(pod: Node3D, aim: Vector3, delta: float, ring_ref: Node3D = null) -> void:
	var ring := ring_ref if is_instance_valid(ring_ref) else pod.get_node_or_null("WeaponRing") as Node3D
	if ring == null or not ring.is_inside_tree():
		return
	var pz := pod.global_basis.z
	var rz := (pod.global_basis * _level(pod, ring)).z
	var yaw := weapon_ring_yaw(atan2(rz.x, rz.z), aim, delta)
	var turn := Basis(Vector3.UP, wrapf(yaw - atan2(pz.x, pz.z), -PI, PI))
	ring.basis = _bank_local(pod) * turn


static func add_fairlead(pod: Node3D) -> Node3D:
	var carriage := pod.get_node_or_null("Fairlead") as Node3D
	if carriage != null:
		return carriage
	carriage = Node3D.new()
	carriage.name = "Fairlead"
	pod.add_child(carriage)
	var exit := pod.find_child("RopeExit", true, false) as Node3D
	if exit != null:
		exit.owner = null
		exit.reparent(carriage, false)
		exit.position = Vector3(0.0, 0.0, -LineView.FAIRLEAD_RADIUS)
		exit.rotation = Vector3.ZERO
		var collar_at := exit.position + Vector3.BACK * 0.08
		for side in [-1.0, 1.0]:
			var brace := MeshInstance3D.new()
			brace.name = "FairleadYoke"
			brace.mesh = PropMeshes.bevel_prop_box(Vector3(0.07, 0.095, 0.39))
			Palette.override_surface(brace, 0, Palette.solid(Palette.COPPER))
			brace.position = collar_at + Vector3(side * 0.095, 0.0, 0.16)
			carriage.add_child(brace)
		var collar := MeshInstance3D.new()
		collar.name = "FairleadCollar"
		collar.mesh = preload("res://src/presentation/craft/enemy_boss_craft.gd").reward_canister_band(0.145, 0.07)
		Palette.override_surface(collar, 0, Palette.solid(Palette.BRASS))
		collar.rotation.x = PI * 0.5
		collar.position = collar_at
		carriage.add_child(collar)
	return carriage


# The carriage and the arm on it point where the rope goes, whether the hook holds something, flies or comes home.
func steer_hook(pod: Node3D, kit, view, delta: float, carriage: Node3D = null) -> void:
	var hooked: bool = kit.get("hooked") == true
	var loose: Vector3 = view.loose_hook() if view != null and not hooked else Vector3.INF
	var craft := pod.get_node_or_null(CraftBall.NODE_NAME)
	if craft != null:
		craft.held_at = kit.anchor if hooked else loose
	if hooked:
		steer_fairlead(pod, kit.anchor, delta, carriage)
	elif loose.is_finite():
		steer_fairlead(pod, pod.global_position + view.rope_way(), INF, carriage)
	elif view != null and view.hanger.visible:
		steer_fairlead(pod, view.hanger_to, INF if view.hanger_fresh else delta, carriage)


func steer_fairlead(pod: Node3D, anchor: Vector3, delta: float, carriage_ref: Node3D = null) -> void:
	if not pod.is_inside_tree():
		return
	var carriage := carriage_ref if is_instance_valid(carriage_ref) else pod.get_node_or_null("Fairlead") as Node3D
	if carriage == null:
		return
	var pz := pod.global_basis.z
	var cz := (pod.global_basis * _level(pod, carriage)).z
	var yaw := LineView.fairlead_yaw(atan2(cz.x, cz.z), pod.global_position, anchor, delta)
	var turn := Basis(Vector3.UP, wrapf(yaw - atan2(pz.x, pz.z), -PI, PI))
	carriage.basis = _bank_local(pod) * turn


static func _bank_local(pod: Node3D) -> Basis:
	return pod.get_meta("bank_local", Basis.IDENTITY)


static func _level(pod: Node3D, carrier: Node3D) -> Basis:
	var bank: Basis = pod.get_meta("bank_local", Basis.IDENTITY)
	if bank == Basis.IDENTITY:
		return carrier.basis.orthonormalized()
	return (bank.inverse() * carrier.basis).orthonormalized()


static func carrier_bank(pod: Node3D) -> Basis:
	var local := _bank_local(pod)
	if not pod.is_inside_tree():
		return local
	var p := pod.global_basis.orthonormalized()
	return p * local * p.inverse()


static func _holders(pod: Node3D, visible_only := true) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var base := pod.get_node_or_null("CarrierBank") as Node3D
	if base != null:
		out.append(base)
	for layer in pod.get_children():
		if not String(layer.name).begins_with("HeftC") or not layer is Node3D or (visible_only and not (layer as Node3D).visible):
			continue
		for sub in layer.get_children():
			var holder := sub.get_node_or_null("CarrierBank") as Node3D
			if holder != null and (not visible_only or (sub as Node3D).visible):
				out.append(holder)
	return out


static func _frame_in(pod: Node3D, node: Node3D) -> Transform3D:
	var frame := Transform3D.IDENTITY
	var at := node.get_parent() as Node3D
	while at != null and at != pod:
		frame = _rest_transform(at) * frame
		at = at.get_parent() as Node3D
	return frame


static func _rest_transform(node: Node3D) -> Transform3D:
	var local := node.transform
	if node.has_meta("heft_rest"):
		local.origin = node.get_meta("heft_rest")
	return local


static func _bank_key(pod: Node3D) -> String:
	var key := ""
	var ring := pod.get_node_or_null("WeaponRing")
	for scope in [pod, ring]:
		if scope == null:
			continue
		for child in scope.get_children():
			if String(child.name).begins_with("HeftC") and child is Node3D:
				key += "1" if (child as Node3D).visible else "0"
	return key


static func _bank_hull(pod: Node3D, visible_only := true) -> Dictionary:
	var key := _bank_key(pod) if visible_only else "all"
	if visible_only and pod.has_meta("bank_hull") and pod.get_meta("bank_hull")["key"] == key:
		return pod.get_meta("bank_hull")
	var ring := pod.get_node_or_null("WeaponRing") as Node3D
	var brackets := PackedVector3Array()
	for holder in _holders(pod, visible_only):
		var frame := _frame_in(pod, holder)
		for v in _points_under(holder, holder, true, visible_only):
			brackets.append(frame * v)
	var hull := {"key": key,
		"ring": CarrierBank.hull(_points_under(ring, ring, false, visible_only)) if ring != null else PackedVector3Array(),
		"brackets": CarrierBank.hull(brackets)}
	if visible_only:
		pod.set_meta("bank_hull", hull)
	return hull


static func _mesh_hull_points(mesh: Mesh) -> PackedVector3Array:
	if mesh.has_meta("_bank_hull_pts"):
		return mesh.get_meta("_bank_hull_pts")
	var raw := PackedVector3Array()
	for i in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(i)
		if arrays.size() > Mesh.ARRAY_VERTEX and arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array:
			raw.append_array(arrays[Mesh.ARRAY_VERTEX])
	var pts: PackedVector3Array = CarrierBank.hull(raw)
	mesh.set_meta("_bank_hull_pts", pts)
	return pts


static func _points_under(node: Node3D, top: Node3D, origins: bool, visible_only := true, to := Transform3D.IDENTITY) -> PackedVector3Array:
	var out := PackedVector3Array()
	var here := to if node == top else to * _rest_transform(node)
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		out.append_array(here * _mesh_hull_points((node as MeshInstance3D).mesh))
	elif origins and node != top:
		out.append(here.origin)
	for child in node.get_children():
		if child is Node3D and not (visible_only and not (child as Node3D).visible):
			out.append_array(_points_under(child, top, origins, visible_only, here))
	return out


static func add_bracket_carrier(pod: Node3D) -> Node3D:
	var holder := pod.get_node_or_null("CarrierBank") as Node3D
	if holder != null:
		return holder
	holder = Node3D.new()
	holder.name = "CarrierBank"
	pod.add_child(holder)
	for part_name in BRACKET_PARTS:
		var part := pod.get_node_or_null(part_name) as Node3D
		if part != null:
			part.reparent(holder, false)
	return holder


static func update_carrier_bank(pod: Node3D, normal: Vector3, delta: float) -> Basis:
	if not pod.is_inside_tree():
		return Basis.IDENTITY
	var prev_normal: Vector3 = pod.get_meta("bank_normal", Vector3.UP)
	if normal == Vector3.UP and prev_normal == Vector3.UP and pod.get_meta("bank_local", Basis.IDENTITY) == Basis.IDENTITY and pod.get_meta("bank_residual", 0.0) == 0.0:
		return Basis.IDENTITY
	var smoothed := CarrierBank.smooth(prev_normal, normal, delta, BANK_RATE)
	pod.set_meta("bank_normal", smoothed)
	var p := pod.global_basis.orthonormalized()
	var face := p.inverse() * smoothed
	if CarrierBank.UP.cross(face).length() < CarrierBank.FLAT and pod.get_meta("bank_local", Basis.IDENTITY) == Basis.IDENTITY and pod.get_meta("bank_residual", 0.0) == 0.0:
		return Basis.IDENTITY
	var carriers: Array[Node3D] = []
	var ring: Node3D = null
	if pod.has_meta("_bank_carriers"):
		carriers = pod.get_meta("_bank_carriers")
		ring = pod.get_meta("_bank_ring") if pod.has_meta("_bank_ring") else null
	else:
		for carrier_name in ["WeaponRing", "Fairlead"]:
			var c := pod.get_node_or_null(carrier_name) as Node3D
			if c != null:
				carriers.append(c)
		ring = pod.get_node_or_null("WeaponRing") as Node3D
		pod.set_meta("_bank_carriers", carriers)
		pod.set_meta("_bank_ring", ring)
	var yaw := 0.0
	if ring != null:
		var z := _level(pod, ring).z
		yaw = atan2(z.x, z.z)
	var hull := _bank_hull(pod)
	var solved := CarrierBank.solve(hull["ring"], yaw, hull["brackets"], face)
	var angle: float = solved["angle"]
	var residual := 0.0 if solved["clears"] else maxf(0.0, float(solved["reach"]) - CarrierBank.LIMIT)
	pod.set_meta("bank_residual", residual)
	if residual <= 0.0:
		pod.remove_meta("bank_warned")
	elif CarrierBank.UP.cross(face).length() >= CarrierBank.FLAT and (not pod.has_meta("bank_warned") or pod.get_meta("bank_warned") != hull["key"]):
		pod.set_meta("bank_warned", hull["key"])
		push_warning("hero_assets: no carrier bank clears the %.2f m limit (%.3f m over) for hull %s" % [CarrierBank.LIMIT, residual, hull["key"]])
	var bank := CarrierBank.basis_for(face, angle)
	var levels: Array[Basis] = []
	for c in carriers:
		levels.append(_level(pod, c))
	pod.set_meta("bank_local", bank)
	for i in carriers.size():
		carriers[i].basis = bank * levels[i]
	for holder in _holders(pod, false):
		holder.basis = bank
	return p * bank * p.inverse()


static func weapon_ring_yaw(yaw: float, aim: Vector3, delta: float) -> float:
	if Vector2(aim.x, aim.z).length_squared() < 0.0001:
		return yaw
	return lerp_angle(yaw, atan2(-aim.x, -aim.z), 1.0 - exp(-WEAPON_RING_RATE * delta))


func shell_of(player: Node) -> Dictionary:
	return _players.get(player.get_instance_id(), {})


const HEFT_LAYERS := [2, 3, 4, 5]
const HEFT_SLAM_FROM := 0.10
const HEFT_SLAM_SECONDS := 0.18
const HEFT_STAGGER := 0.06
const HEFT_FLING_SECONDS := Accretion.FLING_SECONDS
const REPLACE_PREFIXES := ["Replace_", "Replace."]
const READY_EMIT := 1.6
const DECOR_SPOT := Vector3(-12.6, 1.2, 1.8)

var shell_assets := {}
var _shell_assets_read := false
var warning_log: Array[String] = []
var _ready_glow := false


func _assets() -> Dictionary:
	if not _shell_assets_read and shell_assets.is_empty():
		shell_assets = Cosmetics.asset_paths()
		shell_assets.merge(BallLooks.asset_paths(ball_look(), SHELLS.keys()), true)
	_shell_assets_read = true
	return shell_assets


func ball_look() -> String:
	var tuning = ctx.get("tuning") if ctx != null else null
	return tuning.option(Tuning.BALL_LOOK_KEY) if tuning != null else BallLooks.TODAY


static func previewing() -> Node:
	var painter: Node = (load("res://src/presentation/hero_assets.gd") as GDScript).new()
	painter.ctx = {"tuning": Tuning.new()}
	return painter


static func _layer_path(base: String, heft_class: int) -> String:
	return "%s_c%d.%s" % [base.get_basename(), heft_class, base.get_extension()]


static func shell_path(pilot: String, variant: String, heft_class: int, paths: Dictionary) -> String:
	if not SHELLS.has(pilot) or heft_class < 1 or heft_class > 5:
		return ""
	var default_path := String(SHELLS[pilot])
	var base := ""
	if variant == "":
		base = String(paths.get(pilot, default_path))
	else:
		var row := Cosmetics.row(variant)
		if not row.is_empty() and (row.get("slot", "") != "shell" or row.get("pilot", "") != pilot):
			return ""
		if not paths.has(variant):
			return ""
		base = String(paths[variant])
		if heft_class > 1 and paths.has("%s_c%d" % [variant, heft_class]):
			return String(paths["%s_c%d" % [variant, heft_class]])
	return base if heft_class == 1 else _layer_path(base, heft_class)


func _loadable(path: String) -> bool:
	if path == "":
		return false
	if _scenes.has(path):
		return _scenes[path] != null
	return ResourceLoader.exists(path)


func _warn_logged(key: String, text: String) -> void:
	if not _warned.has(key):
		warning_log.append(text)
	_warn_once(key, text)


func shell_layers(pilot: String, variant: String, paths: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var use := variant
	if use != "" and not _loadable(shell_path(pilot, use, 1, paths)):
		_warn_logged("shell_variant:" + use, "hero_assets: shell variant '%s' unavailable for %s; showing the default shell" % [use, pilot])
		use = ""
	var base := shell_path(pilot, use, 1, paths)
	out.append(base if _loadable(base) else "")
	for n in HEFT_LAYERS:
		if BallLooks.is_look(base):
			out.append("")
			continue
		var path := shell_path(pilot, use, n, paths)
		if use != "" and not _loadable(path):
			_warn_logged("shell_layer:%s:%d" % [use, n], "hero_assets: shell variant '%s' lacks its class %d layer; borrowing the default" % [use, n])
			path = shell_path(pilot, "", n, paths)
		if not _loadable(path):
			_warn_logged("shell_default_layer:%s:%d" % [pilot, n], "hero_assets: %s has no class %d layer; nothing shows for it" % [pilot, n])
			path = ""
		out.append(path)
	return out


func _strip_lights(root: Node, source: String) -> int:
	var lights: Array[Node] = []
	if root is Light3D:
		lights.append(root)
	lights.append_array(root.find_children("*", "Light3D", true, false))
	for light in lights:
		if light == root:
			continue
		light.get_parent().remove_child(light)
		light.free()
	if not lights.is_empty():
		_warn_logged("light:" + source, "hero_assets: '%s' ships %d light node(s); stripped" % [source, lights.size()])
	return lights.size()


func _addon(path: String) -> Node:
	if path == "":
		return null
	var node := _scene(path)
	if node != null:
		_strip_lights(node, path)
	return node


static func _replace_target(node_name: String) -> String:
	for prefix in REPLACE_PREFIXES:
		if node_name.begins_with(prefix):
			return node_name.substr(prefix.length())
	return ""


static func apply_replacements(scope: Node, source: Node, on: bool) -> int:
	var changed := 0
	var stack: Array[Node] = [source]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		stack.append_array(node.get_children())
		var target_name := _replace_target(String(node.name))
		if target_name == "":
			continue
		var target := _find_outside(scope, target_name, source)
		if target == null:
			continue
		var visuals: Array[Node] = [target]
		visuals.append_array(target.find_children("*", "VisualInstance3D", true, false))
		var count := int(target.get_meta("replace_count", 0))
		if on:
			target.set_meta("replace_count", count + 1)
			if count > 0:
				continue
			for v in visuals:
				if v is VisualInstance3D and not v.has_meta("replace_layers"):
					v.set_meta("replace_layers", v.layers)
					v.layers = 0
		else:
			if count <= 0:
				continue
			target.set_meta("replace_count", count - 1)
			if count > 1:
				continue
			for v in visuals:
				if v is VisualInstance3D and v.has_meta("replace_layers"):
					v.layers = int(v.get_meta("replace_layers"))
					v.remove_meta("replace_layers")
		changed += 1
	return changed


static func _find_outside(scope: Node, node_name: String, exclude: Node) -> Node:
	var stack: Array[Node] = [scope]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node == exclude:
			continue
		if String(node.name) == node_name:
			return node
		stack.append_array(node.get_children())
	return null


static func _split(scene: Node) -> Dictionary:
	var core := scene.find_child("Core", true, false) as Node3D
	var pod := scene.find_child("Pod", true, false) as Node3D
	if core == null or pod == null:
		scene.free()
		return {}
	core.get_parent().remove_child(core)
	pod.get_parent().remove_child(pod)
	scene.free()
	add_fairlead(pod)
	add_bracket_carrier(pod)
	return {"core": core, "pod": pod}


func mount_weapon(pod: Node3D, pilot: String) -> Node3D:
	var seat := pod if pilot in COCKPIT_WEAPONS else pod.get_node_or_null("WeaponRing") as Node3D
	if seat == null or not WEAPONS.has(pilot):
		return null
	var held := seat.get_node_or_null(WEAPON_NODE) as Node3D
	if held != null:
		return held
	var weapon := _addon(String(WEAPONS[pilot])) as Node3D
	if weapon == null:
		return null
	weapon.name = WEAPON_NODE
	weapon.transform = Transform3D.IDENTITY
	for wsub in weapon.find_children("*", "GeometryInstance3D", true, false):
		(wsub as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wsub.set_meta("no_shadow", true)
	if weapon is GeometryInstance3D:
		(weapon as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		weapon.set_meta("no_shadow", true)
	var wr := pod.get_node_or_null("WeaponRing")
	if wr != null:
		if wr is GeometryInstance3D:
			(wr as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			wr.set_meta("no_shadow", true)
	seat.add_child(weapon)
	return weapon


func shell_warm_paths_for(pilot: String = "runner_gunner") -> Array[String]:
	var paths := _assets()
	var out: Array[String] = []
	for path in shell_layers(pilot, "", paths):
		if path != "" and not out.has(path) and ResourceLoader.exists(path):
			out.append(path)
	var weapon := String(WEAPONS.get(pilot, ""))
	if weapon != "" and not out.has(weapon) and ResourceLoader.exists(weapon):
		out.append(weapon)
	for look_path in BallLooks.warm_paths(ball_look()):
		if not out.has(look_path):
			out.append(look_path)
	return out


func warm_shell_step_for(pilot: String = "runner_gunner", step_index := 0, part_mode := "both") -> Array[Node3D]:
	var out: Array[Node3D] = []
	var look := ball_look()
	if step_index == 0 and part_mode == "cockpit":
		if BallLooks.PLATED.has(look):
			var croot := Node3D.new()
			croot.name = "HeroShellWarmRoll_0_cockpit"
			PilotGearKit.mount_cockpit_rig(croot, Palette.ARC)
			InkOutline.apply(croot, "pilot")
			BallLooks.ride(look, croot)
			out.append(croot)
		return out
	var paths := _assets()
	var layers := shell_layers(pilot, "", paths)
	if step_index < 0 or step_index >= layers.size() or layers[step_index] == "":
		return out
	var scene := _addon(layers[step_index])
	if scene == null:
		return out
	var parts := _split(scene)
	if parts.is_empty():
		return out
	var core: Node3D = parts.core
	var pod: Node3D = parts.pod
	var roll := Node3D.new()
	roll.name = "HeroShellWarmRoll_%d_%s" % [step_index, part_mode]
	var keep: Array[Node3D] = []
	if step_index == 0:
		if part_mode == "core":
			BallLooks.replate(look, core)
			paint(core, {})
			var rec := {"core": core, "pod": pod, "layers": {}, "pilot": pilot, "variant": "", "heft": 1, "shown": {}, "tints": {}}
			_dress_ball(look, rec)
			InkOutline.apply(core, "pilot")
			pod.free()
			keep = [core]
		elif part_mode == "pod":
			BallLooks.furnish(look, pod)
			mount_weapon(pod, pilot)
			paint(pod, {})
			var rec := {"core": core, "pod": pod, "layers": {}, "pilot": pilot, "variant": "", "heft": 1, "shown": {}, "tints": {}}
			_dress_ball(look, rec)
			InkOutline.apply(pod, "pilot")
			core.free()
			keep = [pod]
		else:
			BallLooks.replate(look, core)
			BallLooks.furnish(look, pod)
			mount_weapon(pod, pilot)
			paint(core, {})
			paint(pod, {})
			var rec := {"core": core, "pod": pod, "layers": {}, "pilot": pilot, "variant": "", "heft": 1, "shown": {}, "tints": {}}
			_dress_ball(look, rec)
			if BallLooks.PLATED.has(look):
				PilotGearKit.mount_cockpit_rig(pod, Palette.ARC)
			InkOutline.apply(core, "pilot")
			InkOutline.apply(pod, "pilot")
			keep = [core, pod]
	else:
		var n: int = HEFT_LAYERS[step_index - 1]
		BallLooks.replate(look, core, n)
		BallLooks.strip(look, pod)
		paint(core, {})
		paint(pod, {})
		InkOutline.apply(core, "pilot")
		InkOutline.apply(pod, "pilot")
		keep = [core, pod]
	for part in keep:
		if part.get_parent() != null:
			part.get_parent().remove_child(part)
		for sub in part.find_children("*", "Node3D", true, false):
			(sub as Node3D).visible = true
		roll.add_child(part)
	BallLooks.ride(look, roll)
	out.append(roll)
	return out


static func shell_warm_paths(pilot: String = "runner_gunner") -> Array[String]:
	var ha := new()
	var out := ha.shell_warm_paths_for(pilot)
	ha.free()
	return out


static func warm_shell_step(pilot: String = "runner_gunner", step_index := 0, part_mode := "both") -> Array[Node3D]:
	var ha := new()
	var out := ha.warm_shell_step_for(pilot, step_index, part_mode)
	ha.free()
	return out


func fit_shell_into(ball: Node3D, pilot: String, variant: String, heft_class: int, tints: Dictionary, pod_parent: Node3D = null) -> Dictionary:
	var finish: Array[Callable] = []
	var rec := start_shell(ball, pilot, variant, heft_class, tints, finish, pod_parent)
	for step in finish:
		step.call()
	return rec


# The roster drains these steps over successive draws beneath the portrait.
# All unfinished nodes belong to the ball so switching cards can cancel safely.
func start_shell(ball: Node3D, pilot: String, variant: String, heft_class: int, tints: Dictionary, finish: Array[Callable], pod_parent: Node3D = null) -> Dictionary:
	var paths := _assets()
	var layers := shell_layers(pilot, variant, paths)
	if layers[0] == "":
		return {}
	var base := _addon(layers[0])
	if base == null:
		return {}
	var parts := _split(base)
	if parts.is_empty():
		_warn_once("scene:" + layers[0], "hero_assets: scene '%s' lacks Core/Pod; keeping primitive fallback" % layers[0])
		return {}
	var core: Node3D = parts.core
	var pod: Node3D = parts.pod
	core.name = "HeroCore"
	pod.name = "HeroPod"
	BallLooks.replate(ball_look(), core)
	BallLooks.furnish(ball_look(), pod)
	# Customize frames the pilot through the front of the pod, behind the weapon mount.
	if ball.name != &"PreviewBall":
		mount_weapon(pod, pilot)
	var rec := {"core": core, "pod": pod, "layers": {}, "pilot": pilot, "variant": variant, "heft": 1, "shown": {}, "tints": tints}
	var ring_holders: Array = []
	for i in HEFT_LAYERS.size():
		var n: int = HEFT_LAYERS[i]
		var core_holder := Node3D.new()
		core_holder.name = "HeftC%d" % n
		var pod_holder := Node3D.new()
		pod_holder.name = "HeftC%d" % n
		var layer := _addon(layers[i + 1])
		if layer != null:
			var layer_parts := _split(layer)
			if layer_parts.is_empty():
				_warn_logged("layer_split:" + layers[i + 1], "hero_assets: layer '%s' lacks Core/Pod; nothing shows for it" % layers[i + 1])
			else:
				for key in ["core", "pod"]:
					var part: Node3D = layer_parts[key]
					part.transform = Transform3D.IDENTITY
					if key == "core":
						BallLooks.replate(ball_look(), part, n)
					else:
						BallLooks.strip(ball_look(), part)
					(core_holder if key == "core" else pod_holder).add_child(part)
				var layer_ring := (layer_parts.pod as Node3D).get_node_or_null("WeaponRing") as Node3D
				var base_ring := pod.get_node_or_null("WeaponRing") as Node3D
				if layer_ring != null and base_ring != null:
					var ring_holder := Node3D.new()
					ring_holder.name = "HeftC%d" % n
					ring_holder.visible = false
					layer_ring.get_parent().remove_child(layer_ring)
					ring_holder.add_child(layer_ring)
					base_ring.add_child(ring_holder)
					SignalLifetime.listen(ring_holder, pod_holder.visibility_changed, func(): ring_holder.visible = pod_holder.visible)
					ring_holders.append([pod_holder, ring_holder])
		for holder in [core_holder, pod_holder]:
			holder.visible = false
			for mi in holder.find_children("*", "MeshInstance3D", true, false):
				mi.set_meta("heft_rest", (mi as Node3D).position)
		core.add_child(core_holder)
		pod.add_child(pod_holder)
		rec.layers[n] = {"core": core_holder, "pod": pod_holder}
		rec.shown[n] = false
	paint(core, tints)
	paint(pod, tints)
	ball.add_child(core)
	_show_earned(rec)
	(pod_parent if pod_parent != null else ball).add_child(pod)
	set_heft_class(rec, heft_class, false)
	for pair in ring_holders:
		pair[1].visible = pair[0].visible
	finish.append(_dress_hull.bind(rec))
	finish.append(InkOutline.apply.bind(core, "pilot"))
	finish.append(InkOutline.apply.bind(pod, "pilot"))
	finish.append(_finish_hull.bind(rec))
	return rec


static func _dress_ball(look: String, rec: Dictionary) -> void:
	BallLooks.dress(look, rec)
	if CraftBall.worn(look, String(rec.get("pilot", ""))):
		CraftBall.take_over(rec)


# The shared plating hides what an earned shell looked like, and the coat that rolls over it hides the paint.
# So the shell's own fittings go on top, and the coat is told what to wear.
func _show_earned(rec: Dictionary) -> void:
	if not BallLooks.PLATED.has(ball_look()):
		return
	ShellRelief.fit(rec.core, rec.variant, material("paint"))
	RollGlass.wear(rec.core.get_parent(), rec.tints.get("paint", Color.TRANSPARENT), ShellRelief.has(rec.variant))


func _dress_hull(rec: Dictionary) -> void:
	var pod: Node3D = rec.pod
	_dress_ball(ball_look(), rec)
	if BallLooks.PLATED.has(ball_look()):
		PilotGearKit.mount_cockpit_rig(pod, rec.tints.get("class", Palette.ARC))
		if CraftBall.worn(ball_look(), rec.pilot):
			CraftBall.take_over(rec)
	for sub_name in ["Gyro", "GyroInner", "Cockpit", "Fairlead", "PodMount"]:
		var sub := pod.find_child(sub_name, true, false)
		if sub is GeometryInstance3D:
			(sub as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _finish_hull(rec: Dictionary) -> void:
	var pod: Node3D = rec.pod
	_bank_hull(pod, false)
	if _ready_glow:
		_glow_rec(rec, true)


func repaint_shell(rec: Dictionary, tints: Dictionary) -> void:
	if rec.is_empty():
		return
	rec["tints"] = tints
	paint(rec.core, tints)
	paint(rec.pod, tints)
	_show_earned(rec)
	_dress_ball(ball_look(), rec)
	InkOutline.apply(rec.core, "pilot")
	InkOutline.apply(rec.pod, "pilot")


func set_heft_class(rec: Dictionary, heft_class: int, animate := true) -> void:
	if rec.is_empty():
		return
	rec["heft"] = heft_class
	var stagger := 0
	for n in HEFT_LAYERS:
		var want: bool = n <= heft_class
		if bool(rec.shown.get(n, false)) == want:
			continue
		rec.shown[n] = want
		var pair: Dictionary = rec.layers[n]
		for key in ["core", "pod"]:
			var holder: Node3D = pair[key]
			if not is_instance_valid(holder):
				continue
			var scope: Node = rec.core if key == "core" else rec.pod
			var old = holder.get_meta("heft_tween") if holder.has_meta("heft_tween") else null
			if old is Tween and old.is_valid():
				old.kill()
			_rest(holder)
			if want:
				holder.visible = true
				apply_replacements(scope, holder, true)
				if animate and holder.is_inside_tree():
					_slam(holder, stagger * HEFT_STAGGER)
			else:
				apply_replacements(scope, holder, false)
				if animate and holder.is_inside_tree():
					_fling(holder)
				else:
					holder.visible = false
		stagger += 1


static func _rest(holder: Node3D) -> void:
	for mi in holder.find_children("*", "MeshInstance3D", true, false):
		if mi.has_meta("heft_rest"):
			(mi as Node3D).position = mi.get_meta("heft_rest")


static func _outward(mi: Node3D) -> Vector3:
	var rest: Vector3 = mi.get_meta("heft_rest", mi.position)
	var dir := rest.normalized() if rest.length() > 0.001 else Vector3.UP
	return dir


func _slam(holder: Node3D, delay: float) -> void:
	var meshes := holder.find_children("*", "MeshInstance3D", true, false)
	if meshes.is_empty():
		return
	var tween := holder.create_tween().set_parallel(true)
	for mi in meshes:
		var rest: Vector3 = mi.get_meta("heft_rest", (mi as Node3D).position)
		(mi as Node3D).position = rest + _outward(mi) * HEFT_SLAM_FROM
		tween.tween_property(mi, "position", rest, HEFT_SLAM_SECONDS).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	holder.set_meta("heft_tween", tween)


func _fling(holder: Node3D) -> void:
	var meshes := holder.find_children("*", "MeshInstance3D", true, false)
	if meshes.is_empty():
		holder.visible = false
		return
	var tween := holder.create_tween()
	tween.set_parallel(true)
	for mi in meshes:
		var rest: Vector3 = mi.get_meta("heft_rest", (mi as Node3D).position)
		tween.tween_property(mi, "position", rest + _outward(mi) * 0.6, HEFT_FLING_SECONDS).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(func():
		holder.visible = false
		_rest(holder))
	holder.set_meta("heft_tween", tween)


func _on_heft_class(heft_class: int, _heft: float) -> void:
	for rec in _players.values():
		var shell = rec.get("shell", {})
		if shell is Dictionary and not shell.is_empty() and is_instance_valid(rec.get("core")):
			set_heft_class(shell, heft_class, true)


func ready_material(tint: Color) -> Material:
	var key := "class_accent_ready:%s" % tint.to_html()
	if _materials.has(key):
		return _materials[key]
	var base := material("class_accent", tint) as StandardMaterial3D
	var mat := base.duplicate() as StandardMaterial3D
	mat.resource_name = "class_accent_ready"
	mat.emission_energy_multiplier = FlashGuard.emit(READY_EMIT)
	_materials[key] = mat
	return mat


func _glow_rec(rec: Dictionary, on: bool) -> int:
	var swapped := 0
	var tint: Color = rec.get("tints", {}).get("class", Color.WHITE)
	var calm := material("class_accent", tint)
	var lit := ready_material(tint)
	for root in [rec.get("core"), rec.get("pod")]:
		if root == null or not is_instance_valid(root):
			continue
		var meshes: Array[Node] = [root]
		meshes.append_array(root.find_children("*", "MeshInstance3D", true, false))
		for mi in meshes:
			if not (mi is MeshInstance3D) or mi.mesh == null:
				continue
			for i in mi.mesh.get_surface_count():
				var current: Material = BallLooks.unwindowed(mi.get_surface_override_material(i))
				if on and current == calm:
					_swap_material(mi, i, lit)
					swapped += 1
				elif not on and current == lit:
					_swap_material(mi, i, calm)
					swapped += 1
				elif current != null and current.resource_name in ["kest_fuse", "kest_fuse_ready"]:
					var fuse := kest_fuse_material(on)
					if current != fuse:
						_swap_material(mi, i, fuse)
						swapped += 1
	return swapped


func set_ready_glow(on: bool) -> void:
	_ready_glow = on
	for rec in _players.values():
		var shell = rec.get("shell", {})
		if shell is Dictionary and not shell.is_empty():
			_glow_rec(shell, on)


func _connect_optional(bus: Object, signal_name: String, callback: Callable) -> void:
	if bus == null or not bus.has_signal(signal_name):
		return
	for info in bus.get_signal_list():
		if String(info.name) == signal_name:
			var bound := callback.unbind(info.args.size()) if info.args.size() > 0 else callback
			bus.connect(signal_name, bound)
			_reaction_connections.append({"bus": bus, "event": signal_name, "callback": bound})
			return


func _connect_shell_events() -> void:
	if ctx == null or ctx.events == null:
		return
	var bus = ctx.events
	if bus.has_signal("heft_class_changed") and not bus.is_connected("heft_class_changed", _on_heft_class):
		bus.connect("heft_class_changed", _on_heft_class)
		_reaction_connections.append({"bus": bus, "event": "heft_class_changed", "callback": _on_heft_class})
	if bus.has_signal("heft_class_dropped") and not bus.is_connected("heft_class_dropped", _on_heft_class):
		bus.connect("heft_class_dropped", _on_heft_class)
		_reaction_connections.append({"bus": bus, "event": "heft_class_dropped", "callback": _on_heft_class})
	_connect_optional(bus, "ultimate_ready", set_ready_glow.bind(true))
	_connect_optional(bus, "ultimate_started", set_ready_glow.bind(false))
	_connect_optional(bus, "ultimate_cancelled", set_ready_glow.bind(false))
	_connect_optional(bus, "shot_fired", _on_weapon_shot_fired)
	_connect_optional(bus, "part_gained", _on_weapon_part_gained)
	_connect_optional(bus, "hunt_closed", _pilots_look_back)
	_connect_optional(bus, "run_started", sync_players)
	_connect_optional(bus, "stage_entered", _schedule_rig_warm)
	_connect_optional(bus, "boss_arena_entered", _schedule_rig_warm)


# At what has just locked onto the back of the ball.
func _pilots_look_back() -> void:
	for rec in _players.values():
		var glance = rec.get("glance")
		if is_instance_valid(glance):
			glance.look_back()


func sync_players() -> void:
	var look := ball_look()
	for rec in _players.values():
		var player = rec.get("player")
		if not is_instance_valid(player):
			continue
		_fit(rec)
		if BallLooks.PLATED.has(look):
			BallLooks.ride(look, player.roll_node(), player.shown_position())
		_steer_pod(rec, player, 0.0)


func sync_weapon_rig(pod: Node3D, shot_bits_mask: int, part_ids: Array) -> Node3D:
	if pod == null or not is_instance_valid(pod):
		return null
	var ring := pod.get_node_or_null("WeaponRing") as Node3D
	if ring == null:
		return null
	var mods := WeaponRigFx.mods_for(shot_bits_mask, WeaponRigFx.tags_from_parts(part_ids))
	var existing := ring.get_node_or_null(WeaponRigFx.NODE_NAME) as Node3D
	if mods.is_empty():
		if existing != null:
			existing.sync_build(0, [])
		return existing
	var rig := WeaponRigFx.ensure_on(ring)
	if rig != null:
		rig.sync_build(shot_bits_mask, part_ids)
		if BallLooks.PLATED.has(ball_look()) and not rig.cutaway_dressed():
			var ring_mount := rig.get_node_or_null("RingMount")
			if ring_mount != null:
				var bare_core := Node.new()
				BallLooks.dress(ball_look(), {"core": bare_core, "pod": ring_mount})
				bare_core.free()
				var horde_on := is_inside_tree() and get_tree() != null and get_tree().root != null and bool(get_tree().root.get_meta("horde_active", false))
				if not horde_on:
					InkOutline.apply(ring_mount, "pilot")
			rig.mark_cutaway_dressed()
	return rig


func _live_weapon_driver() -> Variant:
	var spawner = ctx.get("spawner") if ctx != null else null
	var driver = spawner.get("weapon_driver") if spawner != null else null
	return driver if driver != null and driver.has_method("state_snapshot") else null


func _on_weapon_shot_fired() -> void:
	if _live_weapon_driver() != null:
		return
	for rec in _players.values():
		var pod_raw = rec.get("pod")
		var pod: Node3D = pod_raw as Node3D if is_instance_valid(pod_raw) else null
		if pod == null:
			continue
		var ring := pod.get_node_or_null("WeaponRing") as Node3D
		if ring == null:
			continue
		var rig := ring.get_node_or_null(WeaponRigFx.NODE_NAME)
		if rig != null:
			rig.on_shot_fired("plain", 1.0)


func _on_weapon_part_gained() -> void:
	var bits := _live_shot_bits()
	var parts := _live_parts()
	for rec in _players.values():
		rec["rig_dirty"] = true
		var pod_raw = rec.get("pod")
		var pod: Node3D = pod_raw as Node3D if is_instance_valid(pod_raw) else null
		if pod != null:
			var rig := sync_weapon_rig(pod, bits, parts)
			rec["rig_pod"] = pod
			rec["rig_bits"] = bits
			rec["rig_look"] = ball_look()
			rec["rig_parts_count"] = parts.size()
			rec["rig_parts"] = parts.duplicate()
			rec["rig_ref"] = rig
			rec["rig_dirty"] = false


func _live_shot_bits() -> int:
	var build = ctx.get("build") if ctx != null else null
	return int(build.shot_bits()) if build != null and build.has_method("shot_bits") else 0


func _live_parts() -> Array:
	var run = ctx.get("run") if ctx != null else null
	return run.parts if run != null and run.get("parts") != null else []


func _step_weapon_rig(rec: Dictionary, delta: float) -> void:
	var pod_raw = rec.get("pod")
	var pod: Node3D = pod_raw as Node3D if is_instance_valid(pod_raw) else null
	if pod == null:
		return
	var rig_raw = rec.get("rig_ref")
	var rig: Node3D = rig_raw as Node3D if is_instance_valid(rig_raw) else null
	var bits: int = int(rec.get("rig_bits", -1))
	var look: String = String(rec.get("rig_look", ""))
	var parts: Array
	var run = ctx.get("run") if ctx != null else null
	var run_parts_n: int = (run.parts as Array).size() if run != null and run.get("parts") != null else -1
	var need_poll: bool = bits < 0 or (_tuck_tick % 32) == 0 or bool(rec.get("rig_dirty", false)) or (run_parts_n >= 0 and run_parts_n != int(rec.get("rig_parts_count", -1)))
	if need_poll:
		parts = _live_parts()
		bits = _live_shot_bits()
		look = ball_look()
	else:
		parts = rec.get("rig_parts", [])
	var need_sync: bool = rec.get("rig_dirty", false) or rec.get("rig_pod") != pod or int(rec.get("rig_bits", -1)) != bits or String(rec.get("rig_look", "")) != look or parts.size() != int(rec.get("rig_parts_count", -1))
	if not need_sync and rig_raw != null and rig == null:
		need_sync = true
	if need_sync:
		rig = sync_weapon_rig(pod, bits, parts)
		rec["rig_pod"] = pod
		rec["rig_bits"] = bits
		rec["rig_look"] = look
		rec["rig_parts_count"] = parts.size()
		rec["rig_parts"] = parts.duplicate()
		rec["rig_ref"] = rig
		rec["rig_dirty"] = false
	elif rig == null:
		var ring := pod.get_node_or_null("WeaponRing") as Node3D
		if ring != null:
			rig = ring.get_node_or_null(WeaponRigFx.NODE_NAME) as Node3D
			if rig != null:
				rec["rig_ref"] = rig
	if rig == null or not is_instance_valid(rig):
		return
	var driver = _live_weapon_driver()
	var snap: Dictionary = driver.state_snapshot() if driver != null else {}
	if not rec.has("reduced_pref") or (_tuck_tick % 8) == 0:
		rec["reduced_pref"] = profile != null and profile.has_method("get_setting") and bool(profile.get_setting("reduced_motion", false))
	var reduced: bool = MotionPrefs.reduced_motion or PilotAntics.reduced_motion or bool(rec["reduced_pref"])
	rig.step(delta, snap, reduced)


func _addon_path(id: String, slot: String) -> String:
	var row := Cosmetics.row(id)
	if row.is_empty() or row.get("slot", "") != slot or not row.has("asset"):
		return ""
	var path := String(_assets().get(row["asset"], ""))
	if path == "" or not _loadable(path):
		_warn_logged("addon:" + id, "hero_assets: %s '%s' has no delivered art; showing the default look" % [slot, id])
		return ""
	return path


func fit_outfit(pilot_node: Node3D, id: String, tints := {}) -> Array:
	return fit_outfit_scene(pilot_node, _addon_path(id, "outfit") if id != "" else "", tints)


func fit_outfit_scene(pilot_node: Node3D, path: String, tints := {}) -> Array:
	remove_outfit(pilot_node)
	var outfit := _addon(path)
	if outfit == null:
		return []
	return _mount_on_bones(pilot_node, outfit, tints, "outfit")


func remove_outfit(pilot_node: Node3D) -> void:
	_remove_bone_mounts(pilot_node, "outfit")


func _mount_on_bones(scope: Node3D, scene: Node, tints: Dictionary, kind: String) -> Array:
	var found := scope.find_children("*", "Skeleton3D", true, false)
	var skeleton: Skeleton3D = found[0] if not found.is_empty() else null
	var mounts: Array = []
	if skeleton == null:
		_warn_logged("%s:no_skeleton" % kind, "hero_assets: no Skeleton3D to mount the %s on" % kind)
		scene.free()
		return mounts
	paint(scene, tints)
	var bone_of := {}
	for i in skeleton.get_bone_count():
		bone_of[skeleton.get_bone_name(i).validate_node_name()] = skeleton.get_bone_name(i)
	for part in scene.get_children():
		var bone := String(bone_of.get(String(part.name), part.name))
		if part is AnimationPlayer or skeleton.find_bone(bone) < 0:
			continue
		part.owner = null
		var attach := BoneAttachment3D.new()
		attach.name = "%s_%s" % [kind.capitalize(), bone]
		attach.bone_name = bone
		attach.set_meta("addon", kind)
		part.reparent(attach, false)
		if part is Node3D:
			part.transform = _mount_fit(skeleton, bone) * part.transform
		skeleton.add_child(attach)
		mounts.append(attach)
	for mount in mounts:
		apply_replacements(scope, mount, true)
	var player := scene.find_child("AnimationPlayer", false, false) as AnimationPlayer
	if player != null and not mounts.is_empty():
		_retarget_clips(player, mounts)
		player.owner = null
		player.name = "%sAnimator" % kind.capitalize()
		player.set_meta("addon", kind)
		player.root_node = NodePath("..")
		player.reparent(skeleton, false)
		mounts.append(player)
	scene.free()
	return mounts


func _mount_fit(skeleton: Skeleton3D, bone: String) -> Transform3D:
	var fit := skeleton.find_child("MountFit_" + bone.validate_node_name(), true, false) as Node3D
	if fit == null:
		return Transform3D.IDENTITY
	return Transform3D(Basis.from_scale(Vector3.ONE * fit.transform.basis.get_scale().y), fit.transform.origin)


func _retarget_clips(player: AnimationPlayer, mounts: Array) -> void:
	var under := {}
	for mount in mounts:
		under[String(mount.get_child(0).name)] = String(mount.name)
	for lib_name in player.get_animation_library_list():
		var lib := AnimationLibrary.new()
		var source := player.get_animation_library(lib_name)
		for clip in source.get_animation_list():
			var anim := source.get_animation(clip).duplicate() as Animation
			for i in anim.get_track_count():
				var path := String(anim.track_get_path(i))
				var top := path.get_slice("/", 0).get_slice(":", 0)
				if under.has(top):
					anim.track_set_path(i, NodePath(under[top] + "/" + path))
			lib.add_animation(clip, anim)
		player.remove_animation_library(lib_name)
		player.add_animation_library(lib_name, lib)


func _remove_bone_mounts(scope: Node3D, kind: String) -> void:
	if scope == null or not is_instance_valid(scope):
		return
	for skeleton in scope.find_children("*", "Skeleton3D", true, false):
		for child in skeleton.get_children():
			if child.get_meta("addon", "") == kind:
				if child is BoneAttachment3D:
					apply_replacements(scope, child, false)
				skeleton.remove_child(child)
				child.queue_free()


func fit_bay_decor(workshop: Node3D, id: String) -> Node3D:
	if workshop == null:
		return null
	for child in workshop.get_children():
		if child.get_meta("addon", "") == "bay_decor":
			workshop.remove_child(child)
			child.queue_free()
	var path := _addon_path(id, "bay_decor") if id != "" else ""
	var decor := _addon(path) as Node3D
	if decor == null:
		return null
	decor.name = "BayDecor"
	decor.set_meta("addon", "bay_decor")
	paint(decor, {"class": Palette.AMBER})
	var spot := workshop.find_child("DecorSpot", true, false) as Node3D
	decor.position = workshop.to_local(spot.global_position) if spot != null and spot.is_inside_tree() else (spot.position if spot != null else DECOR_SPOT)
	workshop.add_child(decor)
	return decor


func fit_companion_skin(model: Node3D, id: String) -> Array:
	_remove_bone_mounts(model, "companion_skin")
	var path := _addon_path(id, "companion_skin") if id != "" else ""
	var skin := _addon(path)
	if skin == null:
		return []
	return _mount_on_bones(model, skin, {"class": Palette.AMBER}, "companion_skin")


func _at_rest(rec: Dictionary, speed: float) -> bool:
	return speed < GLANCE_STILL_SPEED and rec.get("reaction", "") == ""


func _fit_pilot(rec: Dictionary) -> void:
	rec["mecha"] = MechaMotion.new(rec.pod, rec.core, rec["class"], Array(_pilot_table(rec["class"]).get("machinery", [])))
	var fitted := fit_pilot_into(rec.pod, rec["class"], rec.player.class_color())
	if fitted.is_empty():
		return
	var pilot: Node3D = fitted.pilot
	var animator = fitted.get("animator")
	rec["animator"] = animator
	rec["pilot"] = pilot
	rec["morph_driver"] = PilotReactions.driver_for(pilot, rec["class"])
	if rec["morph_driver"] != null:
		var reduced: bool = MotionPrefs.reduced_motion or PilotAntics.reduced_motion or bool(rec.get("reduced_pref", false))
		rec["morph_driver"].set_reduced_motion(reduced)
	rec["glance"] = PilotGlance.seat(pilot, rec["class"]) if BallLooks.PLATED.has(ball_look()) else null
	rec["liveliness"] = _dress_live_pilot(rec) if rec["glance"] != null else null
	rec["reaction"] = ""
	rec["priority"] = -1
	rec["cooldowns"] = {}
	rec["queued"] = {}
	rec["base"] = ""
	rec["blend"] = 0.0
	if animator is AnimationPlayer:
		animator.animation_finished.connect(_pilot_finished.bind(rec.player.get_instance_id(), animator))
		_to_base(rec)


func _dress_live_pilot(rec: Dictionary) -> SkeletonModifier3D:
	if not CraftBall.worn(ball_look(), rec["class"]):
		PilotGearKit.mount_pilot_wearables(rec.pilot, rec.player.class_color(), true)
	var live: SkeletonModifier3D = rec.glance.liveliness()
	var pod := rec.pod as Node3D
	var rig := pod.get_node_or_null(BallLooks.COCKPIT_RIG_NODE) if pod != null else null
	if rig == null and pod != null and BallLooks.PLATED.has(ball_look()):
		PilotGearKit.mount_cockpit_rig(pod, rec.player.class_color())
	bind_cockpit(live, pod)
	if live != null:
		if ctx != null and ctx.get("events") != null:
			live.bind_travel(rec.player, ctx.events, rec.morph_driver)
		for clip in MechaMotion.CAST_CLIPS:
			var contact := cast_contact(rec, clip)
			if not contact.is_empty():
				live.bind_handle(clip, rec.mecha.handle(contact.control), contact.seconds)
	return live


static func bind_cockpit(live: SkeletonModifier3D, pod: Node3D) -> void:
	if live == null or pod == null:
		return
	var craft := pod.get_node_or_null(CraftBall.NODE_NAME)
	if craft != null:
		live.bind_cockpit_controls({"yoke": craft.grips})
		return
	var rig := pod.get_node_or_null(BallLooks.COCKPIT_RIG_NODE)
	if rig == null:
		return
	var controls := {}
	for key in COCKPIT_CONTROLS:
		controls[key] = rig.get_node_or_null(COCKPIT_CONTROLS[key])
	live.bind_cockpit_controls(controls)


func pilot_impulse(event: String) -> int:
	var moved := 0
	for rec in _players.values():
		var hit := false
		var live = rec.get("liveliness")
		if live != null and is_instance_valid(live) and live.trigger_reaction(event):
			hit = true
		var pilot = rec.get("pilot")
		if pilot != null and is_instance_valid(pilot) and PilotReactions.drive_reaction(pilot, event, String(rec.get("class", ""))):
			hit = true
		if hit:
			moved += 1
	return moved


func _step_pilot_morphs(rec: Dictionary, delta: float) -> void:
	var pilot = rec.get("pilot")
	if pilot == null or not is_instance_valid(pilot):
		return
	var drv = rec.get("morph_driver")
	if drv == null:
		drv = PilotReactions.driver_for(pilot, String(rec.get("class", "")))
		rec["morph_driver"] = drv
	if drv != null:
		if not rec.has("reduced_pref") or (_tuck_tick % 8) == 0:
			rec["reduced_pref"] = profile != null and profile.has_method("get_setting") and bool(profile.get_setting("reduced_motion", false))
		var reduced: bool = MotionPrefs.reduced_motion or PilotAntics.reduced_motion or bool(rec.get("reduced_pref", false))
		drv.set_reduced_motion(reduced)
		drv.step(delta)


func fit_pilot_into(pod: Node3D, class_id: String, class_color: Color) -> Dictionary:
	var pilot_path := String(PILOTS.get(class_id, ""))
	if pilot_path == "":
		return {}
	var crafted := CraftBall.worn(ball_look(), class_id)
	var pilot := CraftBall.seat_pilot(class_id) if crafted else _scene(ModelVariants.path(pilot_path)) as Node3D
	if pilot == null:
		return {}
	pilot.name = BallLooks.PILOT_NODE
	var placeholder := pod.find_child("Pilot", true, false) as GeometryInstance3D
	if placeholder != null:
		hide_placeholder(placeholder)
	pod.add_child(pilot)
	if not crafted:
		paint(pilot, {"class": class_color})
		BallLooks.light_pilot(ball_look(), pilot, class_id)
		for child in pilot.find_children("*", "MeshInstance3D", true, false):
			(child as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	InkOutline.apply(pilot, "pilot")
	var animator := pilot.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if animator != null and animator.has_animation("idle_loop"):
		var idle_anim := animator.get_animation("idle_loop")
		if idle_anim != null and idle_anim.loop_mode == Animation.LOOP_NONE:
			idle_anim.loop_mode = Animation.LOOP_LINEAR
	return {"pilot": pilot, "animator": animator}


# Sit a fitted pilot down, as Camp does once the day's work is over.
static func sit(pilot: Node3D, class_id: String, place: int) -> SkeletonModifier3D:
	return SeatedPose.seat(pilot, class_id, place)


func _pilot_table(class_id: String) -> Dictionary:
	if _pilot_tables.has(class_id):
		return _pilot_tables[class_id]
	var table := {}
	var stem := String(PILOTS.get(class_id, "")).get_file().trim_prefix("pilot_").trim_suffix("_anim.glb")
	var path := PILOT_TABLES % stem
	if stem != "" and FileAccess.file_exists(path):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed is Dictionary:
			table = parsed
		else:
			_warn_once("pilot_table:" + class_id, "hero_assets: pose table %s does not parse; no contact frames or machinery" % path)
	_pilot_tables[class_id] = table
	return table


func _connect_pilot_events() -> void:
	if ctx == null or ctx.events == null or not _reaction_connections.is_empty():
		return
	var handlers := [_pilot_event_0, _pilot_event_1, _pilot_event_2, _pilot_event_3, _pilot_event_4, _pilot_event_5]
	for info in ctx.events.get_signal_list():
		var event := String(info.name)
		if PilotReactions.rows_for(event).is_empty():
			continue
		if info.args.size() >= handlers.size():
			_warn_once("pilot_event:" + event, "hero_assets: %s carries %d arguments; no pilot handler" % [event, info.args.size()])
			continue
		var callback: Callable = handlers[info.args.size()].bind(event)
		ctx.events.connect(event, callback)
		_reaction_connections.append({"bus": ctx.events, "event": event, "callback": callback})
	var mecha_events := {"shot_fired": _mecha_event.bind("shot").unbind(3),
		"ultimate_started": _mecha_event.bind("ultimate_started").unbind(5),
		"ultimate_landed": _mecha_event.bind("ultimate_ended").unbind(4),
		"ultimate_cancelled": _mecha_event.bind("ultimate_ended").unbind(3),
		"landed": _mecha_event.bind("landed").unbind(1),
		"pressure_changed": _on_pressure_changed}
	for event in MECHA_PEDAL_EVENTS:
		mecha_events[event] = _mecha_event.bind("kick").unbind(MECHA_PEDAL_EVENTS[event])
	for event in mecha_events:
		if ctx.events.has_signal(event):
			ctx.events.connect(event, mecha_events[event])
			_reaction_connections.append({"bus": ctx.events, "event": event, "callback": mecha_events[event]})


func _pilot_event_0(event: String) -> void:
	_on_pilot_event(event, [])


func _pilot_event_1(a, event: String) -> void:
	_on_pilot_event(event, [a])


func _pilot_event_2(a, b, event: String) -> void:
	_on_pilot_event(event, [a, b])


func _pilot_event_3(a, b, c, event: String) -> void:
	_on_pilot_event(event, [a, b, c])


func _pilot_event_4(a, b, c, d, event: String) -> void:
	_on_pilot_event(event, [a, b, c, d])


func _pilot_event_5(a, b, c, d, e, event: String) -> void:
	_on_pilot_event(event, [a, b, c, d, e])


func _on_pilot_event(event: String, args: Array) -> void:
	for rec in _players.values():
		if is_instance_valid(rec.player):
			react(rec.player, event, args)


func react(player: Node, event: String, args: Array = []) -> bool:
	var ids := PilotReactions.rows_for(event)
	if ids.is_empty() and PilotReactions.ROWS.has(event):
		ids = [event]
	for row_id in ids:
		var row: Dictionary = PilotReactions.ROWS[row_id]
		if row.get("pending", false) or not PilotReactions.arg_matches(row, args):
			continue
		return _react_row(player, row)
	return false


func _react_row(player: Node, row: Dictionary) -> bool:
	var rec := shell_of(player)
	if rec.is_empty() or not is_instance_valid(rec.get("animator")):
		return false
	var clip := PilotReactions.clip_for(row, rec["class"])
	var animator: AnimationPlayer = rec.animator
	if not animator.has_animation(clip):
		_note_clip(clip, true)
		return false
	if _reaction_clock < float(rec.cooldowns.get(clip, 0.0)):
		return false
	if int(row.priority) <= int(rec.priority):
		_offer_queue(rec, row, clip)
		return false
	rec.cooldowns[clip] = _reaction_clock + float(row.cooldown)
	_start_reaction(rec, clip, int(row.priority), float(row.get("blend", 0.0)))
	return true


func _offer_queue(rec: Dictionary, row: Dictionary, clip: String) -> void:
	if not row.has("queue") or rec.reaction == "" or _riding(rec):
		return
	var animator: AnimationPlayer = rec.animator
	if animator.current_animation_length - animator.current_animation_position > float(row.queue):
		return
	var held: Dictionary = rec.queued
	if not held.is_empty() and int(held.priority) > int(row.priority):
		return
	rec.queued = {"clip": clip, "priority": int(row.priority), "blend": float(row.get("blend", 0.0)),
		"cooldown": float(row.cooldown)}


func _start_reaction(rec: Dictionary, clip: String, priority: int, blend: float, apply := true) -> void:
	rec.reaction = clip
	rec.priority = priority
	rec.base = ""
	_play(rec, clip, blend, apply)
	var mecha = rec.get("mecha")
	if mecha != null and clip in MechaMotion.CAST_CLIPS:
		var contact := cast_contact(rec, clip)
		if not contact.is_empty():
			mecha.cast(clip, contact.control, contact.seconds)
	var pilot_node = rec.get("pilot")
	if pilot_node != null and is_instance_valid(pilot_node):
		PilotReactions.drive_reaction(pilot_node, clip, String(rec.get("class", "")), priority)
		for outfit_player in pilot_node.find_children("OutfitAnimator", "AnimationPlayer", true, false):
			if outfit_player.has_animation(clip):
				outfit_player.play(clip, blend)


func _play(rec: Dictionary, clip: String, blend: float, apply := true) -> void:
	var animator: AnimationPlayer = rec.animator
	if blend <= 0.0 and animator.is_playing() and animator.current_animation != clip \
			and animator.current_animation not in [PilotReactions.BASES.idle.clip, PilotReactions.BASES.flight.clip, REST_CLIP]:
		blend = INTERRUPT_BLEND
	animator.play(clip, blend)
	if apply:
		animator.advance(0.0)
	rec.blend = blend
	_note_clip(clip)


func cast_contact(rec: Dictionary, clip: String) -> Dictionary:
	var table := _pilot_table(rec["class"])
	var contact: Dictionary = table.get("clips", {}).get(clip, {}).get("contact", {})
	var control := String(contact.get("control", ""))
	var fps := float(table.get("fps", 30))
	var frame := float(contact.get("frame", 0))
	if control != "" and frame >= 1.0 and fps > 0.0:
		return {"control": control, "seconds": (frame - 1.0) / fps}
	var pilot := String(PILOTS.get(rec["class"], "")).get_file().trim_prefix("pilot_").trim_suffix("_anim.glb")
	var key := "contact:%s:%s" % [rec["class"], clip]
	var reason := "hero_assets: pilot %s has no valid contact for %s in %s" % [pilot, clip, PILOT_TABLES % pilot]
	if control.is_empty():
		_warn_once(key, reason)
		return {}
	var seconds: float = 0.4 * rec.animator.get_animation(clip).length
	_warn_once(key, "%s, %s falls back to %.3fs" % [reason, control, seconds])
	return {"control": control, "seconds": seconds}


func _pilot_finished(clip: StringName, player_id: int, animator: AnimationPlayer) -> void:
	var rec: Dictionary = _players.get(player_id, {})
	if rec.is_empty() or rec.animator != animator:
		return
	if String(clip) == REST_CLIP:
		return
	var riding := _riding(rec)
	if String(clip) in PilotReactions.ENDS_ON_RIDE and not riding and animator.has_animation(PilotReactions.RECOVER.clip):
		rec.queued = {}
		_start_reaction(rec, PilotReactions.RECOVER.clip, int(PilotReactions.RECOVER.priority), 0.0, false)
		return
	var held: Dictionary = rec.queued
	rec.queued = {}
	if not held.is_empty() and not riding and animator.has_animation(held.clip) \
			and _reaction_clock >= float(rec.cooldowns.get(held.clip, 0.0)):
		rec.cooldowns[held.clip] = _reaction_clock + float(held.cooldown)
		_start_reaction(rec, held.clip, int(held.priority), float(held.blend), false)
		return
	_to_base(rec, true)


func _to_base(rec: Dictionary, after_clip := false) -> void:
	rec.reaction = ""
	rec.queued = {}
	var animator = rec.get("animator")
	if not is_instance_valid(animator):
		rec.priority = -1
		return
	var base: Dictionary = PilotReactions.BASES.flight if _riding(rec) else PilotReactions.BASES.idle
	if not animator.has_animation(base.clip):
		base = PilotReactions.BASES.idle
	if animator.has_animation(base.clip):
		rec.base = base.clip
		rec.priority = int(base.priority)
		if animator.current_animation != base.clip or not animator.is_playing():
			_play(rec, base.clip, PilotReactions.BASE_BLEND, false)
		return
	_warn_once("pilot_base:" + String(rec["class"]), "hero_assets: pilot %s has no %s; seating by stop and reset" % [rec["class"], base.clip])
	rec.base = ""
	rec.priority = -1
	if after_clip and _play_rest(rec):
		return
	animator.stop()
	for skeleton in rec.pilot.find_children("*", "Skeleton3D", true, false):
		skeleton.reset_bone_poses()


func _play_rest(rec: Dictionary) -> bool:
	var animator: AnimationPlayer = rec.animator
	if not animator.has_animation(REST_CLIP):
		var root := animator.get_node_or_null(animator.root_node)
		if root == null:
			return false
		var library := AnimationLibrary.new()
		var rest := Animation.new()
		rest.length = REST_LENGTH
		for skeleton: Skeleton3D in rec.pilot.find_children("*", "Skeleton3D", true, false):
			var path := String(root.get_path_to(skeleton))
			for bone in skeleton.get_bone_count():
				var pose := skeleton.get_bone_rest(bone)
				var node := NodePath("%s:%s" % [path, skeleton.get_bone_name(bone)])
				for kind in [[Animation.TYPE_POSITION_3D, pose.origin], [Animation.TYPE_ROTATION_3D, pose.basis.get_rotation_quaternion()], [Animation.TYPE_SCALE_3D, pose.basis.get_scale()]]:
					var track := rest.add_track(kind[0])
					rest.track_set_path(track, node)
					rest.track_insert_key(track, 0.0, kind[1])
		library.add_animation(REST_CLIP.get_file(), rest)
		animator.add_animation_library(REST_LIBRARY, library)
	animator.play(REST_CLIP, PilotReactions.BASE_BLEND)
	return true


func _set_piece_phase(rec: Dictionary) -> String:
	var player = rec.get("player")
	if not is_instance_valid(player):
		return "idle"
	var phase = player.get("set_piece_phase")
	if phase is Callable and (phase as Callable).is_valid():
		return String(phase.call())
	return "idle"


func _riding(rec: Dictionary) -> bool:
	return _set_piece_phase(rec) in PilotReactions.RIDE_PHASES


func _note_clip(clip: String, missing := false) -> void:
	var run = ctx.get("run") if ctx != null else null
	if run == null:
		return
	var row: Dictionary = run.get_meta("pilot_clips", {})
	if row.is_empty():
		row = {"played": {}, "missing": 0}
		run.set_meta("pilot_clips", row)
	if missing:
		row["missing"] = int(row.get("missing", 0)) + 1
	else:
		var played: Dictionary = row.get("played", {})
		played[clip] = int(played.get(clip, 0)) + 1
		row["played"] = played


func _mecha_event(what: String) -> void:
	for rec in _players.values():
		var mecha = rec.get("mecha")
		if mecha == null or not is_instance_valid(rec.player):
			continue
		match what:
			"shot":
				rec["still_s"] = 0.0
				mecha.shot()
			"kick":
				mecha.kick()
			"ultimate_started":
				mecha.ultimate_started()
			"ultimate_ended":
				mecha.ultimate_ended()
			"landed":
				mecha.landed()


func _on_pressure_changed(pressure: float) -> void:
	_pressure = pressure


func _step_mecha(rec: Dictionary, player, delta: float) -> void:
	var mecha = rec.get("mecha")
	if mecha == null:
		return
	var velocity: Vector3 = player.state.velocity if player.get("state") != null else Vector3.ZERO
	rec["still_s"] = float(rec.get("still_s", 0.0)) + delta if velocity.length() < GLANCE_STILL_SPEED else 0.0
	mecha.step(delta, _mecha_facts(rec, player) if mecha.needs_facts() else {})


func _mecha_facts(rec: Dictionary, player) -> Dictionary:
	var velocity: Vector3 = player.state.velocity if player.get("state") != null else Vector3.ZERO
	var facts: Dictionary = rec.get("facts_cache", {})
	if facts.is_empty():
		facts = {"slot_ready": {}}
		rec["facts_cache"] = facts
	facts["pressure"] = _pressure
	facts["set_piece_phase"] = _set_piece_phase(rec)
	facts["heft_class"] = _run_heft_class()
	facts["aim"] = _aim_of(velocity)
	facts["idle_still"] = float(rec.get("still_s", 0.0)) >= MechaMotion.IDLE_STILL_S
	facts["reloading"] = false
	facts["gauge_fill"] = 0.0
	var kit = player.get("kit")
	if kit != null:
		facts["gliding"] = kit.get("gliding") == true
		facts["cloaked"] = kit.get("cloaked") == true
	var abilities = player.get("abilities")
	if abilities != null:
		facts["selected_slot"] = String(abilities.get("selected")) if abilities.get("selected") != null else ""
		var meter = abilities.get("meter")
		if meter != null:
			facts["meter_fill"] = float(meter.fraction())
		var ready: Dictionary = facts["slot_ready"]
		for slot in ["weapon", "special", "line"]:
			ready[slot] = bool(abilities.ready(slot))
		if abilities.has_method("gauge"):
			var gf := 0.0
			for sname in ["weapon", "movement", "special", "smash", "line"]:
				var g = abilities.gauge(sname)
				if g != null:
					gf = maxf(gf, float(g.fraction()))
			if abilities.has_method("cast_fraction"):
				gf = maxf(gf, float(abilities.cast_fraction()))
			facts["gauge_fill"] = gf
		elif abilities.has_method("slots"):
			for record in abilities.slots():
				facts["gauge_fill"] = maxf(facts["gauge_fill"], float(record.get("gauge", 0.0)))
	var spawner = ctx.spawner if ctx != null else null
	if spawner != null and spawner.has_method("line_load"):
		facts["line_load"] = 0.0 if (spawner.line_load() as Dictionary).is_empty() else 1.0
	var driver = spawner.get("weapon_driver") if spawner != null else null
	if driver != null:
		if driver.has_method("is_reloading"):
			facts["reloading"] = driver.is_reloading()
			facts["gauge_fill"] = maxf(facts["gauge_fill"], float(driver.charge_fraction()))
		elif driver.has_method("state_snapshot"):
			var cadence: Dictionary = driver.state_snapshot()
			facts["reloading"] = cadence.get("reloading", false) == true
			facts["gauge_fill"] = maxf(facts["gauge_fill"], clampf(float(cadence.get("charge", 0.0)), 0.0, 1.0))
	return facts


static func chunk_index(chunk: Node3D) -> int:
	var y := clampf(chunk.position.y / maxf(Accretion.CHUNK_SEAT, chunk.position.length()), -1.0, 1.0)
	return clampi(roundi((1.0 - y) * Accretion.MAX_CHUNKS / 2.0 - 0.5), 0, Accretion.MAX_CHUNKS - 1)


static func chunk_name(index: int) -> String:
	for band in CHUNK_BANDS:
		if index < band[0]:
			return "chunk_%s_%d" % [band[1], index % 3]
	return "chunk_large_%d" % (index % 3)


class ChunkBatch extends InstanceBuffer:
	var loose_mesh: Mesh

	func transform_for(body: Node3D) -> Transform3D:
		var pose := body.transform
		if is_inside_tree():
			var up := (global_basis * pose.origin).normalized().y
			pose = pose.scaled_local(Vector3.ONE * (1.0 - smoothstep(TUCK_FROM, TUCK_GONE, up)))
		return pose

	func release(chunk: MeshInstance3D) -> void:
		detach(chunk)
		if not chunk.is_queued_for_deletion():
			chunk.mesh = loose_mesh
			chunk.material_override = null
			chunk.layers = 1


func dress_chunk(chunk: MeshInstance3D) -> void:
	if chunk.has_node("HeroChunk"):
		return
	var key := chunk_name(chunk_index(chunk))
	var mesh := mesh_named(CHUNKS_PATH, key)
	if mesh == null:
		InkOutline.apply(chunk, "pilot")
		return
	var shell := chunk.get_parent()
	var batch_name := "HeroChunks_" + key
	var batch := shell.get_node_or_null(NodePath(batch_name)) as ChunkBatch
	if batch == null:
		batch = ChunkBatch.new()
		batch.name = batch_name
		batch.multimesh = MultiMesh.new()
		batch.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		# The rolling batch gets a windowed copy. Detached scrap uses the intact template.
		batch.loose_mesh = _chunk_batch_template(key, mesh, shell.get_script() != Accretion or not shell.on_ring())
		batch.multimesh.mesh = batch.loose_mesh
		InstanceBuffer.reserve(batch.multimesh, Accretion.MAX_CHUNKS / CHUNK_BANDS.size())
		batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shell.add_child(batch)
		_tucked_batches.append(batch)
	hide_placeholder(chunk)
	var marker := Node.new()
	marker.name = "HeroChunk"
	chunk.add_child(marker)
	batch.attach(chunk)
	chunk.tree_exiting.connect(batch.release.bind(chunk), CONNECT_ONE_SHOT)
	_cutaway_rev += 1


func warm_chunk_batch_views_for(band_index: int) -> Array[MultiMeshInstance3D]:
	var out: Array[MultiMeshInstance3D] = []
	if band_index < 0 or band_index >= CHUNK_BANDS.size():
		return out
	var band: Array = CHUNK_BANDS[band_index]
	for sub in 3:
		var key := "chunk_%s_%d" % [band[1], sub]
		var source_mesh := mesh_named(CHUNKS_PATH, key)
		if source_mesh == null:
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _chunk_batch_template(key, source_mesh)
		mm.instance_count = 1
		mm.visible_instance_count = 1
		mm.set_instance_transform(0, Transform3D.IDENTITY)
		var mm_node := MultiMeshInstance3D.new()
		mm_node.name = "HeroChunksWarm_" + key
		mm_node.multimesh = mm
		mm_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		out.append(mm_node)
	return out


func _chunk_batch_template(key: String, source_mesh: Mesh, inked := true) -> Mesh:
	var slot := key if inked else key + "_plain"
	if _chunk_batch_templates.has(slot):
		return _chunk_batch_templates[slot]
	var temp := MeshInstance3D.new()
	temp.mesh = source_mesh
	paint(temp, {})
	if inked:
		InkOutline.apply(temp, "pilot")
	var baked := temp.mesh.duplicate() as Mesh
	for i in baked.get_surface_count():
		var mat := temp.get_surface_override_material(i)
		if mat != null:
			baked.surface_set_material(i, mat)
	temp.free()
	_chunk_batch_templates[slot] = baked
	return baked


func _cap_accretion_meshes(aid: int) -> void:
	_cap_pending.erase(aid)
	var acc_node := instance_from_id(aid) as Node
	if acc_node == null or acc_node.is_queued_for_deletion():
		return
	var hardware: Array[MeshInstance3D] = []
	var feet: Array[MeshInstance3D] = []
	for child in acc_node.get_children():
		if not String(child.name).begins_with("Part_"):
			continue
		for mi in child.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			if not m.has_meta("hero_saved_layers"):
				m.set_meta("hero_saved_layers", m.layers)
			if String(m.name).begins_with("Foot_") or String(m.get_parent().name).begins_with("Foot_"):
				feet.append(m)
			else:
				hardware.append(m)
	var total := hardware.size() + feet.size()
	var budget := MAX_ACCRETION_MESHES
	if total <= budget:
		for m in hardware:
			m.layers = int(m.get_meta("hero_saved_layers", 1))
		for m in feet:
			m.layers = int(m.get_meta("hero_saved_layers", 1))
		return
	var keep_hw := mini(hardware.size(), budget)
	var hw_start := hardware.size() - keep_hw
	for i in hardware.size():
		hardware[i].layers = int(hardware[i].get_meta("hero_saved_layers", 1)) if i >= hw_start else 0
	var keep_feet := maxi(0, budget - keep_hw)
	var feet_start := feet.size() - keep_feet
	for i in feet.size():
		feet[i].layers = int(feet[i].get_meta("hero_saved_layers", 1)) if i >= feet_start else 0


func _tuck_chunks() -> void:
	for i in range(_tucked_batches.size() - 1, -1, -1):
		var batch := _tucked_batches[i]
		if not is_instance_valid(batch):
			_tucked_batches.remove_at(i)
		elif batch.visible:
			batch.refresh()


func _dress_gate(gate) -> void:
	if not is_instance_valid(gate) or not (gate is Node3D) or not gate.is_inside_tree() or gate.has_node("HeroArch"):
		return
	var gate_node := gate as Node3D
	var gates := gate_node.get_parent()
	var rarity := ""
	for offer in gates.offers:
		if (offer["at"] as Vector3).distance_to(gate.global_position) < 0.01:
			rarity = offer["rarity"]
	if rarity == "":
		return
	var arch_mesh := mesh_named(GATE_PATH, "Arch")
	if arch_mesh == null:
		return
	var tints := {"rarity": RewardGates.rarity_color(rarity)}
	var topper := gate.get_node_or_null("Topper") as MeshInstance3D
	for child in gate.get_children():
		if child is MeshInstance3D and child != topper:
			hide_placeholder(child)
	var arch := MeshInstance3D.new()
	arch.name = "HeroArch"
	arch.mesh = arch_mesh
	gate.add_child(arch)
	paint(arch, tints)
	var topper_mesh := mesh_named(GATE_PATH, topper_name(rarity)) if topper != null else null
	if topper != null and topper_mesh != null:
		hide_placeholder(topper)
		for child in topper.get_children():
			if child is GeometryInstance3D:
				hide_placeholder(child)
		var hero_topper := MeshInstance3D.new()
		hero_topper.name = "HeroTopper"
		hero_topper.mesh = topper_mesh
		topper.add_child(hero_topper)
		paint(hero_topper, tints)
	for child in gate.get_children():
		if child is Sprite3D and String(child.name).begins_with("Glyph"):
			var plate_mesh := mesh_named(GATE_PATH, "GlyphPlate1")
			if plate_mesh == null:
				continue
			var plate := MeshInstance3D.new()
			plate.name = "HeroPlate" + String(child.name).trim_prefix("Glyph")
			plate.mesh = plate_mesh
			plate.position = (child as Sprite3D).position + Vector3(0.0, 0.0, -0.14)
			gate.add_child(plate)
			paint(plate, tints)


func warden_of(warden: Node) -> Dictionary:
	return _wardens.get(warden.get_instance_id(), {})


func _warden_scene(path: String) -> Node3D:
	var packed := _packed(path)
	if packed == null:
		return null
	var imported := packed.instantiate() as Node3D
	if imported.get_child_count() != 1 or not imported.get_child(0) is Node3D:
		imported.free()
		return null
	var authored := imported.get_child(0) as Node3D
	imported.remove_child(authored)
	authored.transform = imported.transform * authored.transform
	imported.free()
	return authored


func _dress_warden(warden) -> void:
	if not is_instance_valid(warden):
		return
	if warden.get("mount_driver") != null and warden.mount_driver.has_method("bind_pump"):
		if not warden.has_node("FlumePump"):
			var pump := preload("res://src/presentation/flume_pump.gd").new()
			warden.add_child(pump)
			warden.mount_driver.bind_pump(pump)
			pump.build(warden)
		return
	if warden.get("mount_driver") != null and warden.mount_driver.has_method("bind_winch"):
		if not warden.has_node("GateWinch"):
			var winch := preload("res://src/presentation/dam_winch.gd").new()
			warden.add_child(winch)
			warden.mount_driver.bind_winch(winch)
			winch.build(warden)
		return
	if not is_inside_tree() or not is_instance_valid(warden) or not warden.is_inside_tree() or _wardens.has(warden.get_instance_id()):
		return
	if not warden.has_method("look_node") or not warden.has_method("kit_node"):
		return
	# His clothes have gone their own way by now.
	if warden.has_method("is_dead") and warden.is_dead():
		return
	var look_node = warden.look_node()
	var kit_node = warden.kit_node()
	if look_node == null or kit_node == null or not WARDEN_KITS.has(warden.family):
		return
	if _wears_body(warden):
		_dress_warden_body(warden)
		return
	var base := _warden_scene(WARDEN_BASE)
	var kit := _warden_scene("res://assets/models/warden_kit_%s.glb" % WARDEN_KITS[warden.family])
	if base == null or kit == null:
		if base != null: base.free()
		if kit != null: kit.free()
		_warn_once("warden", "hero_assets: Warden assets unavailable; keeping functional placeholders")
		return
	var tower := base.get_node_or_null("Tower") as MeshInstance3D
	var mount := base.get_node_or_null("Tower/KitMount") as Node3D
	var weak := kit.get_node_or_null("WeakPoint") as Node3D
	if tower == null or mount == null or weak == null or not base.has_node("JawL") or not base.has_node("JawR") or not _has_warden_chunk_nodes(base):
		base.free()
		kit.free()
		_warn_once("warden_nodes", "hero_assets: incomplete Warden asset hierarchy; keeping placeholders")
		return
	base.name = "HeroWarden"
	base.position.y = -warden.HALF_HEIGHT
	base.get_node("Housing").scale = Vector3(0.99, 1.0, 0.99)
	kit.name = "HeroKit"
	var target: Vector3 = kit_node.point_offset() + Vector3.UP * warden.HALF_HEIGHT
	kit.position = target - weak.position
	var old_mount: Vector3 = tower.position + mount.position
	_adapt_warden_tower(tower, kit.position - old_mount, old_mount.y)
	mount.position = kit.position - tower.position
	base.add_child(kit)
	var rec := {"warden": warden, "base": base, "kit": kit, "weak": weak,
		"hidden": [], "materials": {}, "seams": [], "cracks": [], "lens": null, "shutters": [], "queen_hatch": null,
		"jaws": [], "light_rest": {}, "segments": [], "chunk_marks": [], "flights": [],
		"heart_mat": null, "clamp_light_rest": {}, "open_beacon": null, "open_beacon_radius": 0.92,
		"chunks_seen": 4, "core": base.get_node("CoreAssembly"), "mantle": null, "mantle_tool": null}
	if warden.family == "swarm":
		_split_queen_hatch(weak, rec)
	_paint_warden(base, rec)
	var heart := base.find_child("HeartSurface", true, false) as MeshInstance3D
	if heart != null and heart.mesh != null and rec.materials.has("ancient_light"):
		var hm := (rec.materials["ancient_light"] as StandardMaterial3D).duplicate() as StandardMaterial3D
		Palette.override_surface(heart, 0, hm)
		rec.heart_mat = hm
	if look_node.posture_fight():
		_rig_warden_jaws(base, rec)
	_rig_warden_chunks(base, rec)
	if warden.family == "mind":
		var lens := Node3D.new()
		lens.name = "HeroLens"
		lens.position = weak.position
		kit.add_child(lens)
		for child in kit.get_children():
			if child == weak or String(child.name).begins_with("Shutter"):
				var at: Vector3 = child.position - lens.position
				kit.remove_child(child)
				lens.add_child(child)
				child.position = at
				if child != weak:
					rec.shutters.append({"node": child, "rest": at})
		rec.lens = lens
	_mount_mantle(warden, kit, rec)
	warden.add_child(base)
	if not _materials.has("warden_cool_fill"):
		var shader := Shader.new()
		shader.code = """shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_back;
#include "res://assets/shaders/horde_effects.gdshaderinc"
uniform vec3 tint : source_color = vec3(0.659, 0.761, 0.831);
uniform float energy = 0.8;
void vertex() {
	horde_ball_view = (VIEW_MATRIX * vec4(horde_sight_ball.xyz, 1.0)).xyz;
}
void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float coverage = VERTEX.z > horde_ball_view.z ? horde_coverage(VERTEX, horde_ball_view) : 1.0;
	ALBEDO = tint * rim * energy * coverage;
}
"""
		var cool := ShaderMaterial.new()
		cool.shader = shader
		_materials["warden_cool_fill"] = cool
	# Separate MeshInstance3D: a material overlay freed with a Warden logs a null material on headless Godot.
	for part in ["Tower", "Housing"]:
		var view := base.get_node_or_null(part) as MeshInstance3D
		if view != null and view.mesh != null:
			var rim := MeshInstance3D.new()
			rim.name = "CoolFill"
			rim.mesh = view.mesh
			rim.material_override = _materials["warden_cool_fill"]
			rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			rim.set_meta("no_shadow", true)
			rim.set_meta("no_ink", true)
			view.add_child(rim)
	for child in look_node.get_children():
		if child.name != "Badge":
			_hide_warden_tree(child, rec)
	_hide_warden_tree(kit_node, rec)
	_add_warden_strokes(base, look_node, warden, rec)
	for w_part in ["JawL", "JawR", "Tower"]:
		var wp := base.get_node_or_null(w_part)
		if wp != null:
			if wp is GeometryInstance3D:
				(wp as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				wp.set_meta("no_shadow", true)
			for wsub in wp.find_children("*", "GeometryInstance3D", true, false):
				(wsub as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				wsub.set_meta("no_shadow", true)
	for ksub in kit.find_children("*", "GeometryInstance3D", true, false):
		(ksub as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ksub.set_meta("no_shadow", true)
	InkOutline.apply(base, "warden", _warden_owned(rec))
	_wardens[warden.get_instance_id()] = rec
	warden.fit_camera_shell()
	warden.died.connect(_warden_died.bind(warden.get_instance_id()), CONNECT_ONE_SHOT)
	warden.tree_exiting.connect(_forget_warden.bind(warden.get_instance_id()), CONNECT_ONE_SHOT)
	_update_warden(rec)
	if warden.fight() == "posture" and warden.fleet != null:
		var bus = warden.fleet.events()
		if not bus.posture_changed.is_connected(_warden_posture_changed):
			bus.posture_changed.connect(_warden_posture_changed)
		if not bus.stage_entered.is_connected(_warden_stage_entered):
			bus.stage_entered.connect(_warden_stage_entered)
	_dress_mast.call_deferred(warden)


# Godot glTF importer keys rest tracks on every channel; persistent poses apply after mixer_applied.

# The files a Warden of this family is dressed from. None for a family without a body of its own.
static func warden_files(family: String) -> Array[String]:
	var out: Array[String] = []
	if WARDEN_BODIES.has(family):
		out.append(WARDEN_BODIES[family].body)
		out.append_array(WARDEN_BODIES[family].kits)
	return out


# Keeps a file somebody else has loaded, so that the first Warden who wears it does not load it again.
func hold_scene(path: String, scene: PackedScene) -> void:
	if not _scenes.has(path):
		_scenes[path] = scene


# The meshes that body is made of, each with whether it hangs on his bones.
func warden_meshes(family: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for path in warden_files(family):
		var part := _body_scene(path)
		if part == null:
			continue
		for view: MeshInstance3D in part.find_children("*", "MeshInstance3D", true, false):
			out.append({"mesh": view.mesh, "on_bones": view.get_parent() is Skeleton3D})
		part.free()
	return out


func _wears_body(warden) -> bool:
	return WARDEN_BODIES.has(warden.family) and warden.uses_anchor_body()


func _body_scene(path: String) -> Node3D:
	var packed := _packed(path)
	return packed.instantiate() as Node3D if packed != null else null


func _dress_warden_body(warden) -> void:
	var kind: String = warden.family
	var row: Dictionary = WARDEN_BODIES[kind]
	var body := _body_scene(row.body)
	var weak := body.find_child(row.point, true, false) as Node3D if body != null else null
	var player := body.find_child("AnimationPlayer", true, false) as AnimationPlayer if body != null else null
	if body == null or weak == null or player == null:
		if body != null: body.free()
		_warn_once("warden_body:" + kind, "hero_assets: Warden body '%s' unavailable; keeping functional placeholders" % row.body)
		return
	body.name = "HeroWarden"
	body.position.y = -warden.HALF_HEIGHT
	for kit_path in row.kits:
		var kit_part := _body_scene(kit_path)
		if kit_part == null:
			_warn_once("warden_body_kit:" + kit_path, "hero_assets: Warden body kit '%s' unavailable" % kit_path)
			continue
		body.add_child(kit_part)
	var rec := {"warden": warden, "base": body, "body": body, "body_kind": kind, "weak": weak, "kit": null,
		"hidden": [], "materials": {}, "seams": [], "cracks": [], "flights": [], "jaws": [], "mantle": null, "mantle_tool": null,
		"players": body.find_children("*", "AnimationPlayer", true, false), "skeleton": null, "queue": [], "lost": [],
		"dark": [], "final": false, "pose": null, "pose_base": Transform3D.IDENTITY, "perch_pose": {}, "lens": -1,
		"open_mat": null, "open_slot": String(row.get("open_slot", "")), "open_rest": {}, "open_s": 0.0,
		"open_phase": 0.0, "light_rest": {}, "lights_open": false, "crown_seams": [], "drain_mat": null,
		"drain_shared_open": false, "spill_surfaces": [], "spill_mat": null,
		"open_spot_radius": float(row.get("open_spot_radius", 0.0)),
		"open_emit": row.get("open_emit", [WARDEN_OPEN_EMIT_LO, WARDEN_OPEN_EMIT_HI]),
		"open_beacon": null, "open_beacon_radius": float(row.get("open_beacon_radius", 0.0)),
		"seen": {"charging": false, "pulses": warden.pulses, "staggered": warden.staggered(),
			"chunks": warden.chunks_left(), "rides": _driver_count(warden, "rides")}}
	rec.skeleton = body.find_child("Skeleton3D", true, false) as Skeleton3D
	rec.iron = WardenIron.worn_by(warden)
	rec.zinc = WardenIron.in_zinc(warden)
	if rec.iron or rec.zinc:
		for view: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
			view.mesh = WardenIron.mesh_of(view.mesh, view.get_parent() == rec.skeleton, rec.zinc)
	_paint_body(body, rec)
	if rec.iron:
		WardenIron.paint(rec.materials.ancient_enamel)
	elif rec.zinc:
		WardenIron.paint_zinc(rec.materials.ancient_enamel)
	if WARDEN_GLOW.has(warden.variant):
		var vents: StandardMaterial3D = rec.materials.ancient_light
		vents.albedo_color = WARDEN_GLOW[warden.variant]
		vents.emission = vents.albedo_color
	_bind_body_open_light(body, row, rec)
	match kind:
		"reactor":
			for mount in row.mount_parts:
				for part in row.mount_parts[mount]:
					var node := body.find_child(part, true, false) as Node3D
					if node != null:
						node.visible = mount == warden.mounting
		"swarm":
			_own_clip(rec.players[0], "chunk_shed")
		"mind":
			_rig_mind_body(warden, rec)
	var look_node = warden.look_node()
	var kit_node = warden.kit_node()
	for child in look_node.get_children():
		if child.name != "Badge":
			_hide_warden_tree(child, rec)
	_hide_warden_tree(kit_node, rec)
	warden.add_child(body)
	InkOutline.apply(body, "warden", _warden_owned(rec))
	var id: int = warden.get_instance_id()
	for p in rec.players:
		(p as AnimationPlayer).mixer_applied.connect(_hold_body.bind(id))
	(rec.players[0] as AnimationPlayer).animation_finished.connect(_body_clip_finished.bind(id))
	if kind == "mind" and warden.mount_driver != null and warden.mount_driver.has_signal("took_off"):
		SignalLifetime.listen(body, warden.mount_driver.took_off, func(_a: int, _b: int): _play_body(rec, ["takeoff", "glide"]))
		SignalLifetime.listen(body, warden.mount_driver.landed, func(_p: int): _play_body(rec, ["land"]))
	_wardens[id] = rec
	warden.fit_camera_shell()
	if kind == "swarm":
		# His burst paint is ready before the last hit, so that hit does not wait for a shader.
		var wreck := rec.materials.ancient_enamel.duplicate() as StandardMaterial3D
		burst_paint(wreck, rec.zinc)
		PaintKeep.hold(wreck)
		PaintKeep.hold(_lens_faded(wreck))
		if rec.zinc:
			rec.wreck = WardenWreck.new(body, rec.skeleton)
			WardenIron.edge_light(_edge_light(), body)
	warden.died.connect(_warden_died.bind(id), CONNECT_ONE_SHOT)
	warden.tree_exiting.connect(_forget_warden.bind(id), CONNECT_ONE_SHOT)
	_play_body(rec, ["idle"])
	_update_warden(rec)
	warden.wear_solid(rec.skeleton)
	if warden.fight() == "posture" and warden.fleet != null:
		var bus = warden.fleet.events()
		if not bus.posture_changed.is_connected(_warden_posture_changed):
			bus.posture_changed.connect(_warden_posture_changed)
		if not bus.stage_entered.is_connected(_warden_stage_entered):
			bus.stage_entered.connect(_warden_stage_entered)


func _warden_owned(rec: Dictionary) -> Array:
	var shared := _materials.values()
	var out: Array = rec.materials.values().filter(func(mat): return not shared.has(mat))
	if rec.get("open_mat") != null and not out.has(rec.open_mat):
		out.append(rec.open_mat)
	if rec.get("drain_mat") != null and not out.has(rec.drain_mat):
		out.append(rec.drain_mat)
	if rec.get("spill_mat") != null and not out.has(rec.spill_mat):
		out.append(rec.spill_mat)
	if rec.get("heart_mat") != null and not out.has(rec.heart_mat):
		out.append(rec.heart_mat)
	if rec.get("mantle_tool") != null:
		out.append(rec.mantle_tool)
	return out


func _bind_body_open_light(body: Node3D, row: Dictionary, rec: Dictionary) -> void:
	for key in rec.materials:
		if String(key).begins_with("ancient_light"):
			var lm := rec.materials[key] as StandardMaterial3D
			rec.light_rest[key] = {"albedo": lm.albedo_color, "emission": lm.emission}
	if row.has("open_node"):
		var mi := body.find_child(String(row.open_node), true, false) as MeshInstance3D
		if mi != null and mi.mesh != null:
			for i in mi.mesh.get_surface_count():
				var slot := slot_of(mi.mesh, i)
				if slot.begins_with("ancient_light") and rec.materials.has(slot):
					var open_mat := (rec.materials[slot] as StandardMaterial3D).duplicate() as StandardMaterial3D
					Palette.override_surface(mi, i, open_mat)
					rec.open_mat = open_mat
					rec.open_rest = {"albedo": open_mat.albedo_color, "emission": open_mat.emission}
					break
	elif row.has("open_slot"):
		var slot_mat := rec.materials.get(String(row.open_slot)) as StandardMaterial3D
		if slot_mat != null:
			rec.open_mat = slot_mat
			rec.open_rest = {"albedo": slot_mat.albedo_color, "emission": slot_mat.emission}
	elif rec.materials.has("ancient_light"):
		# Single shared lamp slot: turns cream only if its centre lies within WARDEN_OPEN_LAMP_RADIUS_M of WeakPoint;
		# otherwise drains dark while open so only the halo at the blow shows.
		if _shared_lamp_dist_to_point(body, rec.weak) <= WARDEN_OPEN_LAMP_RADIUS_M:
			var shared_mat := rec.materials["ancient_light"] as StandardMaterial3D
			rec.open_mat = shared_mat
			rec.open_slot = "ancient_light"
			rec.open_rest = {"albedo": shared_mat.albedo_color, "emission": shared_mat.emission}
		else:
			rec.drain_shared_open = true
	if row.has("open_spill_nodes"):
		for node_name in row.open_spill_nodes:
			var smi := body.find_child(String(node_name), true, false) as MeshInstance3D
			if smi == null or smi.mesh == null:
				continue
			for i in smi.mesh.get_surface_count():
				var sslot := slot_of(smi.mesh, i)
				if sslot.begins_with("ancient_light") and rec.materials.has(sslot):
					rec.spill_surfaces.append({"node": smi, "surface": i, "rest": rec.materials[sslot]})


func _local_xform(ancestor: Node3D, node: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = node
	while cur != null and cur != ancestor:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


func _shared_lamp_dist_to_point(body: Node3D, weak: Node3D) -> float:
	if weak == null:
		return INF
	var weak_local := _local_xform(body, weak).origin
	var sum_pos := Vector3.ZERO
	var count := 0
	for mi: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		var mi_xf := _local_xform(body, mi)
		for s in mi.mesh.get_surface_count():
			if slot_of(mi.mesh, s) != "ancient_light":
				continue
			var arrays := mi.mesh.surface_get_arrays(s)
			if arrays.is_empty():
				continue
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			if verts.is_empty():
				continue
			var bb := AABB(verts[0], Vector3.ZERO)
			for v in verts:
				bb = bb.expand(v)
			sum_pos += mi_xf * bb.get_center()
			count += 1
	if count == 0:
		return INF
	return (sum_pos / float(count)).distance_to(weak_local)


func _driver_count(warden, key: String) -> int:
	var driver = warden.mount_driver
	if driver == null or not (key in driver):
		return 0
	return int(driver.get(key))


func _warden_finish(slot: String, family: String) -> Material:
	var source := material(slot)
	if not source is StandardMaterial3D:
		return source
	var mat := source as StandardMaterial3D
	if WARDEN_PORCELAIN.has(family) and slot in ["bare_metal", "paint"]:
		var brass := mat.duplicate() as StandardMaterial3D
		brass.vertex_color_use_as_albedo = false
		brass.albedo_color = Color("e9aa48")
		brass.albedo_texture = null
		brass.metallic = 0.68
		brass.roughness = 0.42
		return brass
	if slot.begins_with("ancient_light") or slot == "ancient_enamel":
		mat = mat.duplicate()
		if slot == "ancient_enamel":
			mat.emission_enabled = true
			mat.emission_energy_multiplier = 0.0
			if WARDEN_PORCELAIN.has(family):
				mat.vertex_color_use_as_albedo = true
				mat.albedo_color = Color.WHITE
				mat.roughness = 0.24
	return mat


func _paint_body(root: Node, rec: Dictionary) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var slot := slot_of(mi.mesh, i)
			if slot != "glass" and not SLOTS.has(slot):
				_warn_once(slot, "hero_assets: unknown material slot '%s'" % slot)
				continue
			if not rec.materials.has(slot):
				rec.materials[slot] = _warden_finish(slot, rec.get("body_kind", ""))
			Palette.override_surface(mi, i, rec.materials[slot])
			if slot == "glass" or slot.begins_with("ancient_light") or String(mi.name).begins_with("Shutter") or String(mi.name).begins_with("Vent") or String(mi.name) == "Body":
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.set_meta("no_shadow", true)


func _own_clip(player: AnimationPlayer, clip: String) -> void:
	var shared := player.get_animation_library(&"")
	if shared == null or not shared.has_animation(clip):
		return
	var own := AnimationLibrary.new()
	for clip_name in shared.get_animation_list():
		var anim := shared.get_animation(clip_name)
		own.add_animation(clip_name, anim.duplicate() if clip_name == clip else anim)
	player.remove_animation_library(&"")
	player.add_animation_library(&"", own)


func _rig_mind_body(warden, rec: Dictionary) -> void:
	var body: Node3D = rec.body
	var skel: Skeleton3D = rec.skeleton
	rec.pose = body.find_child("Pose", true, false) as Node3D
	rec.lens = skel.find_bone("Lens") if skel != null else -1
	if rec.weak.get_parent() is BoneAttachment3D:
		rec.weak.position = Vector3.ZERO
	var player: AnimationPlayer = rec.players[0]
	if warden.mounting == "under_island" and skel != null and player.has_animation("grip_falter"):
		rec.stalk = _clip_end_pose(player.get_animation("grip_falter"), skel, ["Stalk1", "Stalk2", "LensMount"])
		rec.seen.staggered = false
	elif warden.mounting == "spires":
		var perch := body.find_child("PosePerch", true, false) as Node3D
		if perch != null and rec.pose != null:
			rec.pose.transform = perch.transform
			rec.pose_base = perch.transform
		if player.has_animation("perch"):
			rec.perch_pose = _clip_end_pose(player.get_animation("perch"), skel, MIND_LENS_BONES, true)
		else:
			push_error("hero_assets: mind body has no clip 'perch'")


func _clip_end_pose(anim: Animation, skel: Skeleton3D, names: Array, exclude := false) -> Dictionary:
	var out := {}
	for t in anim.get_track_count():
		var path := anim.track_get_path(t)
		if path.get_subname_count() == 0:
			continue
		var bone_name := String(path.get_subname(0))
		if (bone_name in names) == exclude:
			continue
		var bone := skel.find_bone(bone_name)
		if bone < 0:
			continue
		var entry: Dictionary = out.get(bone, {})
		match anim.track_get_type(t):
			Animation.TYPE_POSITION_3D:
				entry["position"] = anim.position_track_interpolate(t, anim.length)
			Animation.TYPE_ROTATION_3D:
				entry["rotation"] = anim.rotation_track_interpolate(t, anim.length)
			Animation.TYPE_SCALE_3D:
				entry["scale"] = anim.scale_track_interpolate(t, anim.length)
		out[bone] = entry
	return out


func _set_bone_pose(skel: Skeleton3D, bone: int, entry: Dictionary) -> void:
	if entry.has("position"):
		skel.set_bone_pose_position(bone, entry.position)
	if entry.has("rotation"):
		skel.set_bone_pose_rotation(bone, entry.rotation)
	if entry.has("scale"):
		skel.set_bone_pose_scale(bone, entry.scale)


func _play_body(rec: Dictionary, clips: Array, backwards := false) -> void:
	rec.queue = clips.slice(1)
	_start_body_clip(rec, String(clips[0]), backwards)


func _start_body_clip(rec: Dictionary, clip: String, backwards := false) -> void:
	var blend: float = WARDEN_BODY_BLENDS[rec.body_kind].get(clip, -1.0)
	for p in rec.players:
		var player := p as AnimationPlayer
		if not player.has_animation(clip):
			push_error("hero_assets: %s Warden body player %s has no clip '%s'" % [rec.body_kind, player.get_parent().name, clip])
			continue
		if backwards:
			player.play_backwards(clip, blend)
		else:
			player.play(clip, blend)


func _body_clip_finished(clip: StringName, id: int) -> void:
	var rec := _body_record(id)
	if rec.is_empty():
		return
	if not rec.queue.is_empty():
		_start_body_clip(rec, String(rec.queue.pop_front()))
		return
	if _fallen_wardens.has(id):
		rec.over = true
		return
	if rec.final or (String(clip) == "grip_falter" and rec.warden.staggered()):
		return
	_start_body_clip(rec, "idle")


func _update_warden_body(rec: Dictionary, delta := 0.0) -> void:
	var warden = rec.warden
	var look_node = warden.look_node()
	var kit_node = warden.kit_node()
	var body: Node3D = rec.body
	match rec.body_kind:
		"reactor":
			body.rotation.y = look_node.jaws_node().rotation.y
		"swarm":
			body.rotation.y = look_node.jaws_node().rotation.y + PI * 0.5
		"mind":
			var driver = warden.mount_driver
			var drop: float = float(driver.get("lens_drop")) if driver != null and "lens_drop" in driver else 0.0
			body.position.y = -warden.HALF_HEIGHT + drop
	var core_e: float = float(look_node.core_material().emission_energy_multiplier)
	if absf(core_e - float(rec.get("last_core_e", -1.0))) > 0.002:
		rec["last_core_e"] = core_e
		var base_light := rec.materials.get("ancient_light_base") as StandardMaterial3D
		if base_light != null:
			base_light.emission_energy_multiplier = FlashGuard.emit(core_e)
	if not _update_body_open_lights(rec, delta):
		_dim_lamps(rec, warden.lamps_out())
		var seam: float = LAMP_OUT if warden.lamps_out() else float(kit_node.seam_material().emission_energy_multiplier)
		if absf(seam - float(rec.get("last_body_seam", -1.0))) > 0.002:
			rec["last_body_seam"] = seam
			for key in rec.materials:
				if String(key).begins_with("ancient_light"):
					(rec.materials[key] as StandardMaterial3D).emission_energy_multiplier = 0.0 if key in rec.dark else FlashGuard.emit(seam)
			if rec.get("open_mat") != null and String(rec.get("open_slot", "")) == "" and not rec.iron and not rec.zinc:
				(rec.open_mat as StandardMaterial3D).emission_energy_multiplier = FlashGuard.emit(seam)
	var enamel := rec.materials.get("ancient_enamel") as StandardMaterial3D
	if enamel != null:
		var flash: float = float(warden.whole_flash_amount())
		var body_col: Color = look_node.body_material.albedo_color
		if absf(flash - float(rec.get("last_body_flash", -1.0))) > 0.002 or rec.get("last_body_albedo") != body_col:
			rec["last_body_flash"] = flash
			rec["last_body_albedo"] = body_col
			if rec.iron:
				enamel.albedo_color = Color.WHITE.lerp(WardenIron.STRUCK, FlashGuard.whiten(flash))
			elif rec.zinc:
				enamel.albedo_color = rec.get("coat", Color.WHITE).lerp(WardenIron.ZINC_STRUCK, FlashGuard.whiten(flash))
			else:
				var rest: Color = WARDEN_PORCELAIN.get(warden.family, WARDEN_ENAMEL)
				enamel.albedo_color = rest.lerp(body_col, flash)
		if rec.iron:
			_light_iron(rec, enamel)
		elif rec.zinc:
			_light_zinc(rec)
	_drive_body(rec)
	_hold_body(warden.get_instance_id())


# While one light alone says where to hit, the body's own lamps keep only a rest of their glow and of their paint.
func _dim_lamps(rec: Dictionary, out: bool) -> void:
	if out == rec.get("lamps_out", false):
		return
	rec["lamps_out"] = out
	for key in rec.materials:
		if String(key).begins_with("ancient_light"):
			var lamp := rec.materials[key] as StandardMaterial3D
			if out:
				lamp.set_meta("whole", lamp.albedo_color)
				lamp.albedo_color = lamp.albedo_color.darkened(0.75)
			else:
				lamp.albedo_color = lamp.get_meta("whole")


# Never freed with a Warden or a stage: a light that goes with one takes the renderer down.
func _edge_light() -> OmniLight3D:
	if _edge == null:
		_edge = OmniLight3D.new()
		_edge.name = "WardenEdge"
		add_child(_edge)
	return _edge


func _light_zinc(rec: Dictionary) -> void:
	var open: bool = rec.warden.family_open() or rec.warden.staggered()
	if open != rec.get("zinc_open"):
		rec.zinc_open = open
		rec.coat = WardenIron.ZINC_OPEN if open else Color.WHITE
		_edge.light_color = WardenIron.EDGE_OPEN if open else WardenIron.EDGE_LIGHT
		rec.last_body_flash = -1.0
		var lamp := WardenIron.lamp_of_zinc(open)
		rec.materials.ancient_light.albedo_color = lamp
		rec.materials.ancient_light.emission = lamp
	var lens := get_viewport().get_camera_3d()
	if lens != null:
		_edge.global_position = WardenIron.edge_place(rec.warden.global_position, lens.global_position)


# Returns true while the body owns its open-light state (draining secondary seams and pulsing the opened part in cream).
func _update_body_open_lights(rec: Dictionary, delta: float) -> bool:
	var open_mat := rec.get("open_mat") as StandardMaterial3D
	var drain_shared: bool = bool(rec.get("drain_shared_open", false))
	if (open_mat == null and not drain_shared) or rec.iron or rec.zinc:
		return false
	var is_open: bool = rec.warden.staggered()
	var open_changed: bool = is_open != bool(rec.get("lights_open", false))
	var open_slot: String = rec.get("open_slot", "")
	if open_changed:
		rec.lights_open = is_open
		rec.open_s = 0.0
		rec.open_phase = 0.0
		rec["last_body_seam"] = -1.0
		if not is_open:
			rec["lamps_out"] = false
			for key in rec.light_rest:
				var lm := rec.materials.get(key) as StandardMaterial3D
				if lm != null:
					lm.albedo_color = rec.light_rest[key].albedo
					lm.emission = rec.light_rest[key].emission
			if open_mat != null and open_slot == "" and not rec.open_rest.is_empty():
				open_mat.albedo_color = rec.open_rest.albedo
				open_mat.emission = rec.open_rest.emission
			for entry in rec.crown_seams:
				if is_instance_valid(entry.node):
					entry.node.material_override = entry.rest
			for sp in rec.spill_surfaces:
				if is_instance_valid(sp.node):
					(sp.node as MeshInstance3D).set_surface_override_material(int(sp.surface), sp.rest)
			_update_open_beacon(rec, false, 0.0)
			return false
		for key in rec.materials:
			if String(key).begins_with("ancient_light") and String(key) != open_slot:
				var lm := rec.materials[key] as StandardMaterial3D
				var rest: Dictionary = rec.light_rest.get(key, {})
				if not rest.is_empty():
					lm.albedo_color = (rest.albedo as Color).darkened(0.75)
					lm.emission = rest.emission
				lm.emission_energy_multiplier = 0.0 if key in rec.dark else FlashGuard.emit(WARDEN_OPEN_DRAIN)
		_drain_crown_seams(rec)
		_apply_open_spill(rec)
	if not is_open:
		return false
	var left: float = rec.warden.stagger_left()
	rec.open_s = maxf(float(rec.open_s), left)
	var share: float = clampf(left / maxf(float(rec.open_s), 0.01), 0.0, 1.0)
	var pulse_hz := lerpf(WARDEN_OPEN_PULSE_FAST_HZ, WARDEN_OPEN_PULSE_SLOW_HZ, share)
	var calm := MotionPrefs.reduced_motion
	if not calm:
		rec.open_phase = float(rec.open_phase) + delta * TAU * pulse_hz
	var wave := 1.0 if calm else (0.5 + 0.5 * sin(float(rec.open_phase)))
	if open_mat != null:
		var open_col := CoreDischarge.OPEN_COLOR
		var emit_range: Array = rec.get("open_emit", [WARDEN_OPEN_EMIT_LO, WARDEN_OPEN_EMIT_HI])
		open_mat.albedo_color = open_col
		open_mat.emission = open_col
		open_mat.emission_enabled = true
		open_mat.emission_energy_multiplier = FlashGuard.emit(lerpf(float(emit_range[0]), float(emit_range[1]), wave))
	var spill_mat := rec.get("spill_mat") as ShaderMaterial
	if spill_mat != null and rec.weak != null:
		var spot_r := float(rec.get("open_spot_radius", 0.0))
		var base_spill := WARDEN_OPEN_SPOT_EMIT if spot_r > 0.0 else WARDEN_OPEN_SPILL_EMIT
		spill_mat.set_shader_parameter("open_pos", rec.weak.global_position)
		spill_mat.set_shader_parameter("max_dist", spot_r)
		spill_mat.set_shader_parameter("spill_energy", FlashGuard.emit(base_spill * lerpf(0.86, 1.08, wave)))
	_update_open_beacon(rec, is_open, wave)
	return true


# Lightweight warm-cream orb placed on the Warden (outside HeroWarden so GLB draw counts stay intact) for
# bodies whose authored opening is recessed or occluded by a closed shell (Sinkhole, Headframe, Alpha, Last Boss).
func _update_open_beacon(rec: Dictionary, is_open: bool, wave: float) -> void:
	var radius := float(rec.get("open_beacon_radius", 0.0))
	if radius <= 0.0:
		return
	var beacon := rec.get("open_beacon") as MeshInstance3D
	var ring := rec.get("open_beacon_ring") as MeshInstance3D
	if not is_open:
		if is_instance_valid(beacon):
			beacon.visible = false
		if is_instance_valid(ring):
			ring.visible = false
		return
	var colossal: bool = bool(rec.warden.spec.get("colossal", false))
	var eff_radius := radius * 0.80 if colossal else radius
	var host: Node3D = rec.warden
	if not is_instance_valid(beacon):
		beacon = MeshInstance3D.new()
		beacon.name = "OpenBeacon"
		var sph := SphereMesh.new()
		sph.radius = eff_radius
		sph.height = eff_radius * 2.0
		sph.radial_segments = 18
		sph.rings = 12
		beacon.mesh = sph
		if colossal:
			var smat := ShaderMaterial.new()
			smat.shader = OpenBeaconShader
			smat.set_shader_parameter("core_color", CoreDischarge.OPEN_COLOR)
			smat.set_shader_parameter("energy", FlashGuard.emit(WARDEN_OPEN_SPOT_EMIT))
			beacon.material_override = smat
		else:
			var src := rec.materials.get("ancient_light") as StandardMaterial3D
			if src == null:
				return
			var bmat := src.duplicate() as StandardMaterial3D
			bmat.albedo_texture = null
			bmat.albedo_color = CoreDischarge.OPEN_COLOR
			bmat.emission_enabled = true
			bmat.emission = CoreDischarge.OPEN_COLOR
			bmat.roughness = 0.42
			bmat.emission_energy_multiplier = FlashGuard.emit(WARDEN_OPEN_SPOT_EMIT)
			beacon.material_override = bmat
		beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		beacon.set_meta("no_shadow", true)
		beacon.set_meta("no_ink", true)
		host.add_child(beacon)
		rec.open_beacon = beacon
		if colossal:
			ring = MeshInstance3D.new()
			ring.name = "OpenBeaconRing"
			var tor := TorusMesh.new()
			tor.inner_radius = eff_radius * 0.82
			tor.outer_radius = eff_radius * 1.12
			tor.rings = 24
			tor.ring_segments = 12
			ring.mesh = tor
			var src_r := rec.materials.get("ancient_enamel") as StandardMaterial3D
			if src_r == null:
				src_r = rec.materials.get("bare_metal") as StandardMaterial3D
			var rmat := src_r.duplicate() as StandardMaterial3D
			rmat.albedo_texture = null
			rmat.albedo_color = Color("202429")
			rmat.metallic = 0.65
			rmat.roughness = 0.42
			rmat.emission_enabled = false
			rmat.next_pass = null
			ring.material_override = rmat
			ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			ring.set_meta("no_shadow", true)
			ring.set_meta("no_ink", true)
			host.add_child(ring)
			rec["open_beacon_ring"] = ring
	beacon.visible = true
	var at: Vector3 = rec.warden.strike_point_at() if rec.warden.has_method("strike_point_at") else rec.weak.global_position
	if colossal:
		var flat := Vector3(at.x - host.global_position.x, 0.0, at.z - host.global_position.z)
		var out_dir := flat.normalized() if flat.length_squared() > 0.001 else Vector3.BACK
		# Sink 60% of the shaded orb into the tower and seat the thin dark bezel flush on the surface.
		beacon.global_position = at - out_dir * (eff_radius * 0.60)
		var smat := beacon.material_override as ShaderMaterial
		smat.set_shader_parameter("energy", FlashGuard.emit(lerpf(WARDEN_OPEN_EMIT_LO, WARDEN_OPEN_EMIT_HI, wave) + 0.15))
		if is_instance_valid(ring):
			ring.visible = true
			ring.global_position = at - out_dir * (eff_radius * 0.08)
			var up_axis := Vector3.UP if absf(out_dir.y) < 0.95 else Vector3.RIGHT
			var right_axis := up_axis.cross(out_dir).normalized()
			var ring_up := out_dir.cross(right_axis).normalized()
			ring.global_basis = Basis(right_axis, out_dir, ring_up)
	else:
		var mat := beacon.material_override as StandardMaterial3D
		mat.emission_energy_multiplier = FlashGuard.emit(lerpf(WARDEN_OPEN_EMIT_LO, WARDEN_OPEN_EMIT_HI, wave) + 0.15)
		beacon.global_position = at


func _apply_open_spill(rec: Dictionary) -> void:
	var surfaces: Array = rec.get("spill_surfaces", [])
	if surfaces.is_empty():
		return
	var spill_mat := rec.get("spill_mat") as ShaderMaterial
	if spill_mat == null:
		spill_mat = ShaderMaterial.new()
		spill_mat.shader = OpenSpillShader
		spill_mat.set_shader_parameter("open_color", CoreDischarge.OPEN_COLOR)
		spill_mat.set_shader_parameter("dark_energy", WARDEN_OPEN_DRAIN)
		rec.spill_mat = spill_mat
	var rest: Dictionary = rec.light_rest.get("ancient_light", {})
	if not rest.is_empty():
		spill_mat.set_shader_parameter("dark_albedo", (rest.albedo as Color).darkened(0.75))
	var spot_r := float(rec.get("open_spot_radius", 0.0))
	spill_mat.set_shader_parameter("max_dist", spot_r)
	if rec.weak != null:
		spill_mat.set_shader_parameter("open_pos", rec.weak.global_position)
	for sp in surfaces:
		if is_instance_valid(sp.node):
			(sp.node as MeshInstance3D).set_surface_override_material(int(sp.surface), spill_mat)


# Any emissive attachment mounted on VariantCrown (choir horns, brood amber pods, etc.) drains dark while open.
func _drain_crown_seams(rec: Dictionary) -> void:
	var body: Node3D = rec.body
	var crown := body.get_node_or_null("VariantCrown") if is_instance_valid(body) else null
	if crown == null:
		return
	rec.crown_seams.clear()
	var mats_cache := {}
	for mi: MeshInstance3D in crown.find_children("*", "MeshInstance3D", true, false):
		var ov := mi.material_override as StandardMaterial3D
		if ov == null or not ov.emission_enabled or ov.emission_energy_multiplier <= WARDEN_OPEN_DRAIN:
			continue
		var mid := ov.get_instance_id()
		var dm: StandardMaterial3D = mats_cache.get(mid)
		if dm == null:
			dm = ov.duplicate() as StandardMaterial3D
			dm.albedo_color = ov.albedo_color.darkened(0.78)
			dm.emission = ov.emission
			dm.emission_energy_multiplier = FlashGuard.emit(WARDEN_OPEN_DRAIN)
			mats_cache[mid] = dm
		rec.crown_seams.append({"node": mi, "rest": ov})
		mi.material_override = dm


# An iron Warden's lamps are pale at rest and turn to the open colour with his guard. Only the top band near the blow
# lights on shared-lamp bodies (so the lower honeycomb stays dark and says WHERE).
func _light_iron(rec: Dictionary, enamel: StandardMaterial3D) -> void:
	var open: bool = rec.warden.staggered()
	var left: float = rec.warden.stagger_left()
	if open != rec.get("iron_open"):
		rec.iron_open = open
		rec.iron_open_s = 0.0
		var lamp := CoreDischarge.OPEN_COLOR if open else EventKinds.role_color("neutral")
		rec.materials.ancient_light.albedo_color = lamp
		rec.materials.ancient_light.emission = lamp
		if float(rec.get("open_spot_radius", 0.0)) > 0.0:
			if open:
				_apply_open_spill(rec)
			else:
				for sp in rec.spill_surfaces:
					if is_instance_valid(sp.node):
						(sp.node as MeshInstance3D).set_surface_override_material(int(sp.surface), sp.rest)
	if open:
		rec.iron_open_s = maxf(rec.iron_open_s, left)
		var share := clampf(left / maxf(rec.iron_open_s, 0.01), 0.0, 1.0)
		var spot_r := float(rec.get("open_spot_radius", 0.0))
		if spot_r > 0.0:
			share *= WARDEN_OPEN_IRON_TOP_BAND
			var spill_mat := rec.get("spill_mat") as ShaderMaterial
			if spill_mat != null and rec.weak != null:
				spill_mat.set_shader_parameter("open_pos", rec.weak.global_position)
				spill_mat.set_shader_parameter("max_dist", spot_r)
				spill_mat.set_shader_parameter("spill_energy", FlashGuard.emit(WARDEN_OPEN_SPOT_EMIT))
		var lens := get_viewport().get_camera_3d()
		var metres: float = lens.global_position.distance_to(rec.warden.global_position) if lens != null else 0.0
		WardenIron.light_to(enamel, share, metres)
	_update_open_beacon(rec, open, 1.0)


func _drive_body(rec: Dictionary) -> void:
	var warden = rec.warden
	var seen: Dictionary = rec.seen
	var kind: String = rec.body_kind
	var staggered: bool = warden.staggered()
	if staggered != seen.staggered:
		seen.staggered = staggered
		_body_stagger(rec, staggered)
	var charging: bool = warden.state_name() == "charging"
	if charging and not seen.charging:
		_play_body(rec, [WARDEN_BODY_CHARGE[kind]])
	seen.charging = charging
	if warden.pulses != seen.pulses:
		seen.pulses = warden.pulses
		_body_pulse(rec)
	var chunks: int = warden.chunks_left()
	if chunks < seen.chunks:
		for n in range(5 - seen.chunks, 5 - chunks):
			_body_chunk(rec, n)
		seen.chunks = chunks
	if kind == "swarm":
		var rides := _driver_count(warden, "rides")
		if rides != seen.rides:
			seen.rides = rides
			_play_body(rec, ["hoist_ride"])


func _body_pulse(rec: Dictionary) -> void:
	var warden = rec.warden
	match rec.body_kind:
		"swarm":
			var player: AnimationPlayer = rec.players[0]
			if player.current_animation == "pulse":
				rec.queue = ["active"]
			else:
				_play_body(rec, ["active"])
		"reactor":
			var clips := ["pulse"]
			if WARDEN_REACTOR_PULSE_EXTRA.has(warden.mounting):
				clips.append(WARDEN_REACTOR_PULSE_EXTRA[warden.mounting])
			clips.append("active")
			_play_body(rec, clips)
		"mind":
			_play_body(rec, ["pulse", "active"])


func _body_stagger(rec: Dictionary, open: bool) -> void:
	var warden = rec.warden
	match rec.body_kind:
		"reactor":
			if open:
				_play_body(rec, ["active"])
		"swarm":
			if open:
				_play_body(rec, ["stagger_open"])
		"mind":
			if warden.mounting == "spires":
				var driver = warden.mount_driver
				var flying: bool = driver != null and driver.has_method("flying") and driver.flying()
				if open:
					_play_body(rec, ["knocked_down" if flying else "active"])
			elif open:
				_play_body(rec, ["grip_falter"])
			elif rec.players[0].assigned_animation == "grip_falter":
				_play_body(rec, ["grip_falter", "idle"], true)


func _body_chunk(rec: Dictionary, n: int) -> void:
	var body: Node3D = rec.body
	var clip := ""
	var entry := {}
	match rec.body_kind:
		"reactor":
			clip = "chunk_lost" if n == 1 else "chunk_lost_%d" % (n - 1)
			entry = {"node": body.find_child("Jacket%d" % (n - 1), true, false)}
		"swarm":
			var ring: String = WARDEN_BODIES.swarm.shed_rings[n - 1]
			clip = "chunk_shed"
			_filter_shed(rec.players[0], ring)
			entry = {"bone": rec.skeleton.find_bone(ring) if rec.skeleton != null else -1}
		"mind":
			var finger: Dictionary = MIND_CHUNK_FINGERS[n - 1]
			clip = finger.clip
			var digit := String(finger.seam).right(1)
			var bones := ["Finger%s_0" % digit, "Finger%s_1" % digit, "Finger%s_2" % digit]
			var player: AnimationPlayer = rec.players[0]
			if player.has_animation(clip):
				entry = {"pose": _clip_end_pose(player.get_animation(clip), rec.skeleton, bones)}
			rec.dark.append(finger.seam)
	entry["clip"] = clip
	rec.lost.append(entry)
	var clips := [clip]
	if n >= 4:
		rec.final = true
		clips.append(WARDEN_BODY_FINAL[rec.body_kind])
		if rec.body_kind == "mind":
			rec.dark.append("ancient_light_thumb")
	_play_body(rec, clips)


func _filter_shed(player: AnimationPlayer, ring: String) -> void:
	if not player.has_animation("chunk_shed"):
		return
	var anim := player.get_animation("chunk_shed")
	var rings: Array = WARDEN_BODIES.swarm.shed_rings
	for t in anim.get_track_count():
		var bone := String(anim.track_get_path(t)).get_slice(":", 1)
		if bone in rings:
			anim.track_set_enabled(t, bone == ring)


# A living Warden's record, or that of a body lying where its Warden died. The second has no Warden.
func _body_record(id: int) -> Dictionary:
	if _fallen_wardens.has(id):
		return _fallen_wardens[id]
	var rec: Dictionary = _wardens.get(id, {})
	return rec if not rec.is_empty() and is_instance_valid(rec.warden) else {}


func _hold_body(id: int) -> void:
	var rec := _body_record(id)
	if rec.is_empty() or not is_instance_valid(rec.body):
		return
	var player: AnimationPlayer = rec.players[0]
	var current := String(player.current_animation) if player.is_playing() else ""
	var skel: Skeleton3D = rec.skeleton
	var falling := -1
	if not rec.lost.is_empty() and current == rec.lost.back().clip:
		falling = rec.lost.size() - 1
	match rec.body_kind:
		"reactor":
			for i in rec.lost.size():
				var jacket = rec.lost[i].node
				if is_instance_valid(jacket):
					jacket.visible = i == falling
		"swarm":
			_keep_cells(rec)
			for i in rec.lost.size():
				if i != falling and rec.lost[i].bone >= 0:
					skel.set_bone_pose_scale(rec.lost[i].bone, Vector3.ZERO)
			_seams_out(rec)
		"mind":
			_hold_mind(rec, current, falling)


# The wreck of the zinc Warden keeps the cells he wore, where the clip would throw them all off; a few tear away (_throw_cells).
# Where he lost a ring in the fight, the low broken sockets of its cells show, put there while he tumbles.
func _keep_cells(rec: Dictionary) -> void:
	if not rec.has("cells"):
		return
	var skel: Skeleton3D = rec.skeleton
	var gone := smoothstep(HIVE_BURST_UNTIL_S * 0.4, HIVE_BURST_UNTIL_S * 0.9, rec.lain)
	for cell: Dictionary in rec.cells:
		var bone: int = cell.bone
		if cell.lost:
			var ring := skel.get_bone_parent(bone)
			skel.set_bone_pose(ring, skel.get_bone_rest(ring))
		if cell.tears:
			continue
		skel.set_bone_global_pose(bone, rec.wreck.seat(skel.get_bone_global_rest(bone)))
		if cell.lost:
			skel.set_bone_pose_scale(bone, HIVE_SOCKET * gone)
	# The clip has moved them, too: whoever poses last is seen.
	_throw_cells(rec)


func _throw_cells(rec: Dictionary) -> void:
	# The rig that knows his resting place can be gone before he is.
	if rec.has("struck_at") and rec.rest.is_valid():
		rec.lies_at = rec.rest.call(rec.struck_at)
	var middle: Vector3 = rec.get("lies_at", rec.body.global_position)
	for i in rec.cells.size():
		if rec.cells[i].tears:
			rec.wreck.throw(rec.cells[i].bone, i, rec.lain, middle, _floor_under.bind(rec))


func _floor_under(x: float, z: float, rec: Dictionary) -> float:
	return maxf(rec.ground.height(x, z), rec.get("risen_y", -INF))


# The first touch crushes him. From then on his marks lie where he lies, also when the floor comes up under him.
func _lie_down(rec: Dictionary, gap: float, at: Vector3, floor_y: float) -> void:
	# Only a floor that has come up is level all round him.
	rec.risen_y = floor_y if floor_y > rec.ground.height(at.x, at.z) + 0.05 else -INF
	if gap <= 0.0 and not rec.wreck.landed:
		rec.wreck.land(at - rec.get("struck_at", at))
		_keep_cells(rec)
	if rec.wreck.landed:
		rec.wreck.lie(Vector3(at.x, floor_y, at.z), _floor_under.bind(rec))


func _wreck_cells(skel: Skeleton3D, lost: Array) -> Array:
	var gone := lost.map(func(entry): return entry.bone)
	var cells := []
	var worn := 0
	for bone in skel.get_bone_count():
		if skel.get_bone_name(bone).begins_with("Cell"):
			var bare: bool = skel.get_bone_parent(bone) in gone
			worn += int(not bare)
			cells.append({"bone": bone, "lost": bare, "tears": not bare and worn % HIVE_TEARS_EVERY == 0 and worn <= HIVE_TEARS_EVERY * HIVE_TEARS_MOST})
	return cells


func _seams_out(rec: Dictionary) -> void:
	var lamps: Array = rec.get("lamps", [])
	for i in lamps.size():
		if rec.lain * lamps.size() >= HIVE_LAMPS_OUT_S * i:
			rec.skeleton.set_bone_pose_scale(lamps[i], Vector3.ZERO)


func _hold_mind(rec: Dictionary, current: String, falling: int) -> void:
	var warden = rec.warden
	var skel: Skeleton3D = rec.skeleton
	if skel == null:
		return
	# The palm stays on its tether. The three telescoping joints share the driver's
	# travel even when a lost finger's clip interrupts the opening or return.
	if warden != null and rec.has("stalk"):
		var drop := maxf(0.0, rec.body.position.y + warden.HALF_HEIGHT)
		for bone in rec.stalk:
			var rest := skel.get_bone_rest(bone).origin
			skel.set_bone_pose_position(bone, rest.move_toward(rec.stalk[bone].position, drop / rec.stalk.size()))
	var moving: Dictionary = rec.lost[falling].get("pose", {}) if falling >= 0 else {}
	if not rec.perch_pose.is_empty() and not current in MIND_FLIGHT_CLIPS:
		for bone in rec.perch_pose:
			if not moving.has(bone):
				_set_bone_pose(skel, bone, rec.perch_pose[bone])
	for i in rec.lost.size():
		if i != falling:
			var held: Dictionary = rec.lost[i].get("pose", {})
			for bone in held:
				_set_bone_pose(skel, bone, held[bone])
	if warden == null:
		return
	var to_ball: Vector3 = warden.flat_to_ball()
	if rec.pose != null and to_ball.length() > 0.1:
		var yaw: float = atan2(-to_ball.x, -to_ball.z) - rec.body.global_rotation.y
		rec.pose.transform = Transform3D(Basis(Vector3.UP, yaw), Vector3.ZERO) * rec.pose_base
	_track_lens(rec)


func _track_lens(rec: Dictionary) -> void:
	var skel: Skeleton3D = rec.skeleton
	var lens: int = rec.lens
	var target = rec.warden.target
	if lens < 0 or target == null or not target.has_method("ball_position"):
		return
	var parent := skel.get_bone_parent(lens)
	var parent_pose := skel.get_bone_global_pose(parent) if parent >= 0 else Transform3D.IDENTITY
	var origin: Vector3 = parent_pose * skel.get_bone_pose_position(lens)
	var dir: Vector3 = skel.global_transform.affine_inverse() * (target.ball_position() as Vector3) - origin
	if dir.length() < 0.1:
		return
	dir = dir.normalized()
	var look := Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.95 else Vector3.FORWARD)
	var turned := parent_pose.basis.orthonormalized().inverse() * look * skel.get_bone_global_rest(lens).basis.orthonormalized()
	skel.set_bone_pose_rotation(lens, turned.get_rotation_quaternion())


func _mount_mantle(warden, kit: Node3D, rec: Dictionary) -> void:
	var row: Dictionary = WARDEN_MANTLES.get(int(warden.stage), {})
	if row.is_empty() or row.family != warden.family:
		return
	var mantle := _warden_scene(row.path)
	if mantle == null:
		_warn_once("mantle:" + row.path, "hero_assets: mantle '%s' unavailable; keeping the bare kit" % row.path)
		return
	var groups: Array[Node3D] = []
	for child in mantle.get_children():
		if child is Node3D and MANTLE_MOUNTS.has(String(child.name)):
			groups.append(child)
	var ok := not groups.is_empty()
	for group in groups:
		ok = ok and kit.get_node_or_null(MANTLE_MOUNTS[String(group.name)]) is Node3D
	if not ok:
		mantle.free()
		_warn_once("mantle_nodes:" + row.path, "hero_assets: mantle '%s' does not fit the kit; keeping the bare kit" % row.path)
		return
	var seam := material("ancient_light").duplicate() as StandardMaterial3D
	var tool := material("mantle_tool").duplicate() as StandardMaterial3D
	tool.emission_enabled = true
	tool.emission = WARDEN_GLOW.get(warden.variant, Palette.HAZARD)
	rec["mantle_rest"] = 0.56 if WARDEN_GLOW.has(warden.variant) else 0.0
	var mounted: Array[Node3D] = []
	for group in groups:
		var socket := kit.get_node(MANTLE_MOUNTS[String(group.name)]) as Node3D
		mantle.remove_child(group)
		group.transform = Transform3D.IDENTITY
		socket.add_child(group)
		mounted.append(group)
		_paint_mantle(group, rec, seam, tool)
	mantle.free()
	rec.mantle = mounted
	rec.mantle_tool = tool


func _paint_mantle(root: Node, rec: Dictionary, seam: Material, tool: Material) -> void:
	if root is MeshInstance3D:
		for i in root.mesh.get_surface_count():
			var slot := slot_of(root.mesh, i)
			var mat: Material = null
			match slot:
				"ancient_enamel", "rubber":
					mat = rec.materials.get(slot, material(slot))
				"ancient_light":
					mat = seam
				"mantle_tool":
					mat = tool
					var authored := root.mesh.surface_get_material(i) as StandardMaterial3D
					if authored != null and authored.albedo_texture != null:
						tool.albedo_texture = authored.albedo_texture
						tool.emission_texture = authored.albedo_texture
						tool.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
				"bare_metal":
					mat = material(slot)
			if mat != null:
				Palette.override_surface(root, i, mat)
	for child in root.get_children():
		_paint_mantle(child, rec, seam, tool)


func _update_mantle(rec: Dictionary) -> void:
	var tool := rec.mantle_tool as StandardMaterial3D
	if tool == null:
		return
	var warden = rec.warden
	var lit := 0.0 if warden.staggered() else lerpf(rec.mantle_rest, 1.0, warden.charge_fraction())
	var energy := FlashGuard.emit(lit * 2.0)
	if absf(energy - float(rec.get("last_mantle_energy", -1.0))) <= 0.002:
		return
	rec["last_mantle_energy"] = energy
	tool.emission_energy_multiplier = energy
	if tool.albedo_texture != null:
		if rec.mantle_rest == 0.0:
			tool.emission = Color.WHITE
		var brightness := lerpf(0.03, 1.0, lit)
		tool.albedo_color = Color(brightness, brightness, brightness)
	else:
		tool.albedo_color = tool.emission.lerp(Palette.CHARCOAL, 1.0 - lit)


func _rig_warden_jaws(base: Node3D, rec: Dictionary) -> void:
	for side in [-1.0, 1.0]:
		var jaw := base.get_node("JawL" if side < 0 else "JawR") as MeshInstance3D
		var bounds := jaw.mesh.get_aabb()
		var edge := Vector3(0.0, bounds.position.y, bounds.position.z if side < 0 else bounds.end.z)
		rec.jaws.append({"node": jaw, "rest": jaw.transform, "pivot": jaw.transform * edge, "out": side})
	for key in ["ancient_light_base", "ancient_light"]:
		rec.light_rest[key] = (rec.materials[key] as StandardMaterial3D).emission


func _split_queen_hatch(weak: MeshInstance3D, rec: Dictionary) -> void:
	var body := ArrayMesh.new()
	var cap := ArrayMesh.new()
	for surface in weak.mesh.get_surface_count():
		var target := cap if slot_of(weak.mesh, surface) == "rubber" else body
		target.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, weak.mesh.surface_get_arrays(surface))
		target.surface_set_material(target.get_surface_count() - 1, weak.mesh.surface_get_material(surface))
	if cap.get_surface_count() == 0:
		return
	weak.mesh = body
	var bounds := cap.get_aabb()
	var hinge := Node3D.new()
	hinge.name = "QueenHatch"
	hinge.position = Vector3(bounds.get_center().x, bounds.position.y, bounds.get_center().z)
	weak.add_child(hinge)
	var shutter := MeshInstance3D.new()
	shutter.name = "Shutter"
	shutter.mesh = cap
	shutter.position = -hinge.position
	hinge.add_child(shutter)
	rec.queen_hatch = hinge


func _prewarm_strokes_in_time() -> void:
	var root = ctx.get("root") if ctx != null else null
	if root == null or root.get("test_mode") != false:
		_prewarm_warden_strokes()
		return
	_prewarm_wait = 1


func _schedule_rig_warm(_a = null, _b = null) -> void:
	if AppShell.headless() or not is_inside_tree():
		return
	if _rig_warmed and _rig_warmed_look == ball_look():
		return
	_rig_warm_wait = 2


func _prefetch_default_class_glbs() -> void:
	if AppShell.headless() or ctx == null or PILOTS.is_empty():
		return
	var terrain = ctx.get("terrain")
	if terrain == null or not terrain.has_method("worker_builds") or not terrain.worker_builds():
		return
	var cid := String(PILOTS.keys()[0])
	for p in [SHELLS.get(cid, ""), PILOTS.get(cid, ""), WEAPONS.get(cid, "")]:
		var path := String(p)
		if path != "" and not _scenes.has(path) and not _pilot_loading.has(path) and ResourceLoader.exists(path):
			BackgroundLoads.request(path)
			_pilot_loading[path] = true


func _warm_rig_for_env() -> void:
	if AppShell.headless() or not is_inside_tree():
		return
	var current_look := ball_look()
	if _rig_warmed and _rig_warmed_look == current_look:
		return
	_rig_warmed = true
	_rig_warmed_look = current_look
	_rig_warm_tags = ["kinetic", "arc", "frost", "split", "spiral"]


func _step_rig_warm() -> void:
	if _rig_warm_tags.is_empty() or AppShell.headless() or not is_inside_tree():
		_rig_warm_tags.clear()
		return
	var tag := String(_rig_warm_tags.pop_front())
	var current_look := _rig_warmed_look
	WeaponRigFx.warm_tags(self, [tag], func(rig: Node3D) -> void:
		var ring_mount := rig.get_node_or_null("RingMount")
		if ring_mount != null and BallLooks.PLATED.has(current_look):
			var bare_core := Node.new()
			BallLooks.dress(current_look, {"core": bare_core, "pod": ring_mount})
			bare_core.free()
			InkOutline.apply(ring_mount, "pilot"))


func _step_prewarm() -> void:
	if get_tree().root.get_node_or_null("Boot") != null:
		return
	if _prewarm_wait >= 0:
		_prewarm_wait -= 1
		if _prewarm_wait >= 0:
			return
		if not AppShell.headless() and not _scenes.has(WARDEN_BASE) and ResourceLoader.exists(WARDEN_BASE):
			BackgroundLoads.request(WARDEN_BASE)
			_warden_loading = true
			return
		_begin_warden_stroke_prewarm()
		return
	if _warden_loading:
		var status := BackgroundLoads.status(WARDEN_BASE)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		_warden_loading = false
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			_scenes[WARDEN_BASE] = BackgroundLoads.take(WARDEN_BASE) as PackedScene
		elif status == ResourceLoader.THREAD_LOAD_FAILED:
			BackgroundLoads.drop(WARDEN_BASE)
		_begin_warden_stroke_prewarm()
		return
	if not _warden_stroke_state.is_empty():
		var jobs: Array = _warden_stroke_state["jobs"]
		var deadline := Time.get_ticks_usec() + WARDEN_STROKE_BUDGET_USEC
		while not jobs.is_empty():
			var job: Array = jobs.pop_front()
			_fit_warden_stroke(job[0], job[1], job[2])
			if Time.get_ticks_usec() >= deadline:
				return
		_clear_warden_stroke_state()
		if not _rig_warmed:
			_schedule_rig_warm()


func _begin_warden_stroke_prewarm() -> void:
	var base := _warden_scene(WARDEN_BASE)
	if base == null or not base.has_node("JawL") or not base.has_node("JawR"):
		if base != null:
			base.free()
		if not _rig_warmed:
			_schedule_rig_warm()
		return
	var cue_owner := preload("res://src/combat/enemy.gd").new()
	var look := WardenLook.new()
	cue_owner.add_child(look)
	cue_owner.add_child(base)
	look.build_jaws()
	var jobs: Array = []
	for side in [-1.0, 1.0]:
		var jaw: MeshInstance3D = base.get_node("JawL" if side < 0 else "JawR")
		var faces := jaw.mesh.get_faces()
		var angle: float = side * 1.3
		var normal := Vector3(cos(angle), 0, sin(angle))
		var panel := Node3D.new()
		panel.position = normal * 3.77 + Vector3.UP * 3.9 - jaw.position
		panel.basis = Basis.looking_at(-normal)
		jaw.add_child(panel)
		var seam_levels: Array = look.seam_levels()
		for level in seam_levels.size():
			var row: Array = seam_levels[level]
			for i in 3:
				var old := row[i] as MeshInstance3D
				var seam := MeshInstance3D.new()
				seam.mesh = old.mesh
				seam.material_override = old.material_override
				seam.transform = old.transform
				seam.position *= 0.4
				seam.position.z = 0.04
				seam.scale *= 0.5
				seam.set_meta("no_ink", true)
				panel.add_child(seam)
				jobs.append([seam, jaw, faces])
		var crack: Node3D = cue_owner.add_crack(panel, Vector3(0, 0, 0.08), 0.8)
		for stroke in crack.get_children():
			stroke.set_meta("no_ink", true)
			jobs.append([stroke, jaw, faces])
	_warden_stroke_state = {"cue_owner": cue_owner, "jobs": jobs}


func _prewarm_warden_strokes() -> void:
	var base := _warden_scene(WARDEN_BASE)
	if base == null or not base.has_node("JawL") or not base.has_node("JawR"):
		if base != null: base.free()
		return
	var cue_owner := preload("res://src/combat/enemy.gd").new()
	var look := WardenLook.new()
	cue_owner.add_child(look)
	cue_owner.add_child(base)
	look.build_jaws()
	_add_warden_strokes(base, look, cue_owner, {"seams": [], "cracks": []})
	cue_owner.free()


func _add_warden_strokes(base: Node3D, look: Node3D, cue_owner: Node3D, rec: Dictionary) -> void:
	for side in [-1.0, 1.0]:
		var jaw: MeshInstance3D = base.get_node("JawL" if side < 0 else "JawR")
		var faces := jaw.mesh.get_faces()
		var angle: float = side * 1.3
		var normal := Vector3(cos(angle), 0, sin(angle))
		var panel := Node3D.new()
		panel.position = normal * 3.77 + Vector3.UP * 3.9 - jaw.position
		panel.basis = Basis.looking_at(-normal)
		jaw.add_child(panel)
		var seam_levels: Array = look.seam_levels()
		for level in seam_levels.size():
			var row: Array = seam_levels[level]
			for i in 3:
				var old := row[i] as MeshInstance3D
				var seam := MeshInstance3D.new()
				seam.mesh = old.mesh
				seam.material_override = old.material_override
				seam.transform = old.transform
				seam.position *= 0.4
				seam.position.z = 0.04
				seam.scale *= 0.5
				seam.set_meta("no_ink", true)
				panel.add_child(seam)
				_fit_warden_stroke(seam, jaw, faces)
				rec.seams.append({"node": seam, "source": old})
		var crack: Node3D = cue_owner.add_crack(panel, Vector3(0, 0, 0.08), 0.8)
		for stroke in crack.get_children():
			stroke.set_meta("no_ink", true)
			_fit_warden_stroke(stroke, jaw, faces)
		rec.cracks.append(crack)


func _fit_warden_stroke(stroke: MeshInstance3D, jaw: MeshInstance3D, faces: PackedVector3Array) -> void:
	var span: Vector3 = (stroke.mesh as BoxMesh).size if stroke.mesh is BoxMesh else stroke.mesh.get_aabb().size
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var to_jaw := Transform3D.IDENTITY
	var ancestor: Node3D = stroke
	while ancestor != jaw:
		to_jaw = ancestor.transform * to_jaw
		ancestor = ancestor.get_parent() as Node3D
	var key := "warden_stroke:%s:%s:%s" % [jaw.name, span, to_jaw]
	stroke.material_override.cull_mode = BaseMaterial3D.CULL_DISABLED
	if _meshes.has(key):
		stroke.mesh = _meshes[key]
		return
	var from_jaw := to_jaw.affine_inverse()
	var low := INF
	var high := -INF
	for x in [-0.5, 0.5]:
		for y in [-0.5, 0.5]:
			var height: float = (to_jaw * Vector3(span.x * x, span.y * y, 0)).y
			low = minf(low, height)
			high = maxf(high, height)
	var candidates := PackedVector3Array()
	for i in range(0, faces.size(), 3):
		if maxf(faces[i].y, maxf(faces[i + 1].y, faces[i + 2].y)) >= low and minf(faces[i].y, minf(faces[i + 1].y, faces[i + 2].y)) <= high:
			candidates.append_array(PackedVector3Array([faces[i], faces[i + 1], faces[i + 2]]))
	for row in 17:
		for side in [-0.5, 0.5]:
			var point := to_jaw * Vector3(span.x * side, span.y * (float(row) / 16.0 - 0.5), 0)
			var radial := Vector3(point.x + jaw.position.x, 0, point.z + jaw.position.z).normalized()
			var start := radial * 8.0 + Vector3.UP * point.y - Vector3(jaw.position.x, 0, jaw.position.z)
			var nearest := INF
			var contact := Vector3.ZERO
			for triangle in range(0, candidates.size(), 3):
				var hit = Geometry3D.ray_intersects_triangle(start, -radial, candidates[triangle], candidates[triangle + 1], candidates[triangle + 2])
				if hit != null:
					var distance: float = start.distance_squared_to(hit)
					if distance < nearest:
						nearest = distance
						contact = hit
			if nearest == INF:
				_warn_once("warden_stroke", "hero_assets: Warden stroke missed jaw surface at %s" % point)
				return
			vertices.append(from_jaw * (contact + radial * 0.015))
			normals.append((to_jaw.basis.transposed() * radial).normalized())
		if row > 0:
			var n := row * 2
			indices.append_array(PackedInt32Array([n - 2, n, n - 1, n - 1, n, n + 1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var ribbon := ArrayMesh.new()
	ribbon.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_meshes[key] = ribbon
	stroke.mesh = ribbon


func _adapt_warden_tower(tower: MeshInstance3D, shift: Vector3, top: float) -> void:
	var adapted := ArrayMesh.new()
	for surface in tower.mesh.get_surface_count():
		var arrays := tower.mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		for i in vertices.size():
			var y := vertices[i].y + tower.position.y
			if y > 2.2:
				vertices[i] += shift * ((y - 2.2) / (top - 2.2))
				var shear := Basis(Vector3.RIGHT, Vector3.UP + shift / (top - 2.2), Vector3.BACK)
				normals[i] = (shear.inverse().transposed() * normals[i]).normalized()
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		adapted.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		adapted.surface_set_material(surface, tower.mesh.surface_get_material(surface))
	tower.mesh = adapted


func _paint_warden(root: Node, rec: Dictionary, kit := false) -> void:
	kit = kit or root.name == "HeroKit"
	if root is MeshInstance3D:
		for i in root.mesh.get_surface_count():
			var slot := slot_of(root.mesh, i)
			var key := slot
			if slot == "ancient_light" and not kit:
				if root.name != "HeartSurface":
					key += "_jaw" if String(root.name).begins_with("Jaw") or String(root.name).begins_with("ArmourSegment") else "_base"
			if not rec.materials.has(key):
				rec.materials[key] = _warden_finish(slot, rec.warden.family)
			Palette.override_surface(root, i, rec.materials[key])
		if not String(root.name) in ["Housing", "Tower", "JawL", "JawR", "Body"]:
			root.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.set_meta("no_shadow", true)
	for child in root.get_children():
		_paint_warden(child, rec, kit)


func _hide_warden_mesh(mesh: MeshInstance3D, rec: Dictionary) -> void:
	rec.hidden.append({"mesh": mesh, "layers": mesh.layers, "shadow": mesh.cast_shadow})
	hide_placeholder(mesh)


func _hide_warden_tree(node: Node, rec: Dictionary) -> void:
	if node is MeshInstance3D:
		_hide_warden_mesh(node, rec)
	for child in node.get_children():
		_hide_warden_tree(child, rec)


func _update_warden(rec: Dictionary, delta := 0.0) -> void:
	if rec.get("body") != null:
		_update_warden_body(rec, delta)
		return
	var warden = rec.warden
	var look_node = warden.look_node()
	var kit_node = warden.kit_node()
	var flash: float = warden.whole_flash_amount()
	rec.base.rotation.y = look_node.jaws_node().rotation.y
	rec.weak.scale = kit_node.open_node().scale
	if rec.queen_hatch != null:
		rec.queen_hatch.rotation.z = -PI * 0.5 if warden.family_open() else 0.0
	if rec.lens != null:
		rec.lens.global_basis = kit_node.lens_node().global_basis * Basis(Vector3.UP, PI * 0.5)
		for shutter in rec.shutters:
			shutter.node.position = shutter.rest * (1.5 if warden.family_open() else 1.0)
	var seam_e: float = kit_node.seam_material().emission_energy_multiplier
	if (rec.get("heart_mat") == null or not warden.staggered()) and absf(seam_e - float(rec.get("last_seam", -1.0))) > 0.002:
		rec["last_seam"] = seam_e
		var light: StandardMaterial3D = rec.materials.ancient_light
		light.emission_energy_multiplier = FlashGuard.emit(seam_e)
	var enamel: StandardMaterial3D = rec.materials.ancient_enamel
	var body_mat: StandardMaterial3D = look_node.body_material
	var body_em: Color = body_mat.emission
	var body_em_e: float = body_mat.emission_energy_multiplier
	if absf(flash - float(rec.get("last_flash", -1.0))) > 0.002 or rec.get("last_body_em") != body_em or absf(float(rec.get("last_body_em_e", -1.0)) - body_em_e) > 0.002:
		rec["last_flash"] = flash
		rec["last_body_em"] = body_em
		rec["last_body_em_e"] = body_em_e
		var rest: Color = WARDEN_PORCELAIN.get(warden.family, WARDEN_ENAMEL)
		enamel.albedo_color = rest.lerp(body_mat.albedo_color, flash)
		enamel.emission = EventKinds.role_color("neutral") if not rec.jaws.is_empty() else body_em
		enamel.emission_energy_multiplier = FlashGuard.emit(body_em_e) if flash > 0.0 else 0.0
	var rim: StandardMaterial3D = rec.materials.ancient_light_jaw
	var plate: StandardMaterial3D = look_node.plate_material
	var cued: bool = warden.tint_state != ""
	if cued != rec.get("last_cued") or (cued and (rim.emission != plate.emission or absf(rim.emission_energy_multiplier - plate.emission_energy_multiplier) > 0.002)):
		rec["last_cued"] = cued
		rim.emission = plate.emission if cued else Palette.ANCIENT
		rim.albedo_color = rim.emission
		rim.emission_energy_multiplier = FlashGuard.emit(plate.emission_energy_multiplier) if cued else 0.8
	var levels: int = look_node.lit_levels()
	if levels != rec.get("lit_levels", -1):
		rec["lit_levels"] = levels
		for seam in rec.seams:
			seam.node.visible = seam.source.visible
	if not rec.jaws.is_empty():
		_update_warden_open(rec)
	if warden.chunks_left() != rec.chunks_seen or warden.chunk_cracked() != rec.get("last_cracked", false) or warden.staggered() != rec.get("last_staggered", false):
		rec["last_cracked"] = warden.chunk_cracked()
		rec["last_staggered"] = warden.staggered()
		_update_warden_chunks(rec)
	_update_mantle(rec)


func _update_warden_open(rec: Dictionary) -> void:
	var warden = rec.warden
	var look_node = warden.look_node()
	var jaw_open_val: float = float(look_node.jaw_open())
	var open: bool = warden.staggered()
	if absf(jaw_open_val - float(rec.get("last_jaw_open", -1.0))) > 0.001:
		rec["last_jaw_open"] = jaw_open_val
		var lean: float = deg_to_rad(look_node.JAW_OPEN_DEGREES) * jaw_open_val
		for entry in rec.jaws:
			var turn := Transform3D(Basis(Vector3.RIGHT, entry.out * lean), entry.pivot)
			entry.node.transform = turn * Transform3D(Basis.IDENTITY, -entry.pivot) * entry.rest
	if not rec.get("open_glow_init", false):
		rec["open_glow_init"] = true
		(rec.materials.ancient_enamel as StandardMaterial3D).emission = EventKinds.role_color("neutral")
	if open != rec.get("last_open_core"):
		rec["last_open_core"] = open
		rec.core.visible = open
		if rec.clamp_light_rest.is_empty():
			for key in rec.materials:
				if String(key).begins_with("ancient_light"):
					var m := rec.materials[key] as StandardMaterial3D
					rec.clamp_light_rest[key] = {"albedo": m.albedo_color, "emission": m.emission, "energy": m.emission_energy_multiplier}
			if rec.heart_mat != null:
				var hm := rec.heart_mat as StandardMaterial3D
				rec.clamp_light_rest["__heart__"] = {"albedo": hm.albedo_color, "emission": hm.emission, "energy": hm.emission_energy_multiplier}
		for key in rec.clamp_light_rest:
			if key == "__heart__":
				continue
			var lm := rec.materials[key] as StandardMaterial3D
			var rest: Dictionary = rec.clamp_light_rest[key]
			lm.albedo_color = (rest.albedo as Color).darkened(0.75) if open else rest.albedo
			lm.emission = rest.emission
			lm.emission_energy_multiplier = FlashGuard.emit(WARDEN_OPEN_DRAIN) if open else FlashGuard.emit(float(rest.energy))
		if rec.heart_mat != null:
			var hm := rec.heart_mat as StandardMaterial3D
			var hrest: Dictionary = rec.clamp_light_rest["__heart__"]
			hm.albedo_color = CoreDischarge.OPEN_COLOR if open else hrest.albedo
			hm.emission = CoreDischarge.OPEN_COLOR if open else hrest.emission
			hm.emission_energy_multiplier = FlashGuard.emit(WARDEN_OPEN_SPOT_EMIT) if open else FlashGuard.emit(float(hrest.energy))
	_update_open_beacon(rec, open, 1.0)


func _warden_posture_changed(warden: Node3D, _guard: float, _staggered: bool) -> void:
	var rec := warden_of(warden)
	if not rec.is_empty():
		_update_warden(rec)


func _warden_stage_entered(_stage: int, _retry: bool) -> void:
	for child in get_children():
		if child.has_meta("warden_flight"):
			_clear_warden_fragment(child)
	_clear_fallen_wardens()


func _has_warden_chunk_nodes(base: Node3D) -> bool:
	for path in ["CoreAssembly", "JawL/InnerL", "JawR/InnerR"]:
		if not base.has_node(path):
			return false
	for i in 4:
		if base.find_child("ArmourSegment%d" % i, true, false) == null:
			return false
	return true


func _rig_warden_chunks(base: Node3D, rec: Dictionary) -> void:
	var posture: bool = rec.warden.fight() == "posture"
	rec.core.visible = false
	for i in 4:
		var segment := base.find_child("ArmourSegment%d" % i, true, false) as MeshInstance3D
		if segment != null:
			segment.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rec.segments.append(segment)
		if posture:
			var ahead := _warden_fragment(segment)
			LoosePaint.prepare(ahead, segment)
			ahead.free()
			rec.chunk_marks.append(_warden_chunk_mark(segment))
	for side in ["L", "R"]:
		var inner := base.get_node("Jaw%s/Inner%s" % [side, side]) as MeshInstance3D
		if inner != null:
			inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		inner.visible = posture
		if posture:
			_paint_warden_inner(inner)
	for vi in 3:
		var vent := base.find_child("Vent%d" % vi, true, false) as MeshInstance3D
		if vent != null:
			vent.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if posture:
		rec.weak.visible = false


func _paint_warden_inner(inner: MeshInstance3D) -> void:
	for surface in inner.mesh.get_surface_count():
		var col := Palette.CHARCOAL if slot_of(inner.mesh, surface) == "rubber" else EventKinds.role_color("rust").lerp(Palette.CHARCOAL, 0.55)
		var mat := PropMeshes.weathered_material(col, 0.92, 0.14, 0.0, "warden_inner_" + slot_of(inner.mesh, surface))
		Palette.override_surface(inner, surface, mat)


func _warden_chunk_mark(segment: MeshInstance3D) -> Node3D:
	var mark := Node3D.new()
	mark.name = "ChunkCrack"
	var bounds := segment.mesh.get_aabb()
	var centre := bounds.get_center()
	var normal := Vector3(centre.x + 2.2, 0, centre.z).normalized()
	mark.position = centre
	mark.basis = Basis.looking_at(-normal)
	segment.add_child(mark)
	var base_col := EventKinds.role_color("neutral")
	var mat := PropMeshes.weathered_material(base_col, 0.62, 0.18, 1.2, "warden_crack").duplicate() as StandardMaterial3D
	var points := [Vector2(-0.22, 0.5), Vector2(0.1, 0.17), Vector2(-0.1, -0.12), Vector2(0.2, -0.5)]
	for i in 3:
		var stroke := MeshInstance3D.new()
		stroke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stroke.mesh = PropMeshes.chalk_stroke(0.09, points[i].distance_to(points[i + 1]))
		stroke.material_override = mat
		var mid: Vector2 = (points[i] + points[i + 1]) * 0.5
		stroke.position = Vector3(mid.x, mid.y, 0)
		var direction: Vector2 = points[i + 1] - points[i]
		stroke.rotation.z = -atan2(direction.x, direction.y)
		mark.add_child(stroke)
		_fit_warden_stroke(stroke, segment, segment.mesh.get_faces())
	mark.visible = false
	return mark


func _update_warden_chunks(rec: Dictionary) -> void:
	var warden = rec.warden
	if warden.fight() != "posture" or rec.get("body") != null:
		return
	var lost: int = 4 - warden.chunks_left()
	var seen: int = 4 - rec.chunks_seen
	for i in range(seen, lost):
		_throw_warden_segment(rec, i)
	rec.chunks_seen = warden.chunks_left()
	var staggered_now: bool = warden.staggered()
	var color := EventKinds.state_color("chunk_shatter") if staggered_now else EventKinds.role_color("neutral")
	var color_changed: bool = not rec.has("chunk_mark_color") or rec["chunk_mark_color"] != color
	if color_changed:
		rec["chunk_mark_color"] = color
	for i in 4:
		if i >= rec.segments.size() or not is_instance_valid(rec.segments[i]):
			continue
		rec.segments[i].visible = i >= lost
		if i >= rec.chunk_marks.size():
			continue
		var mark: Node3D = rec.chunk_marks[i]
		if not is_instance_valid(mark):
			continue
		mark.visible = i == lost and warden.chunk_cracked()
		if color_changed:
			for stroke in mark.get_children():
				var mat := stroke.material_override as StandardMaterial3D
				if mat != null:
					mat.albedo_color = color
					mat.emission = color


func _warden_fragment(segment: MeshInstance3D) -> MeshInstance3D:
	var fragment := MeshInstance3D.new()
	fragment.mesh = segment.mesh
	for surface in segment.mesh.get_surface_count():
		var source := segment.get_active_material(surface) as BaseMaterial3D
		if source == null:
			source = material(slot_of(segment.mesh, surface))
		var skin := source.duplicate() as BaseMaterial3D
		skin.cull_mode = BaseMaterial3D.CULL_DISABLED
		Palette.override_surface(fragment, surface, skin)
	return fragment


func _throw_warden_segment(rec: Dictionary, index: int) -> void:
	var segment: MeshInstance3D = rec.segments[index]
	if not is_inside_tree() or not is_instance_valid(segment) or not segment.is_inside_tree():
		return
	var fragment := _warden_fragment(segment)
	fragment.name = "WardenFragment%d" % index
	add_child(fragment)
	fragment.global_transform = segment.global_transform
	LoosePaint.wear(fragment)
	var centre := segment.to_global(segment.mesh.get_aabb().get_center())
	var normal: Vector3 = (centre - rec.base.global_position) * Vector3(1, 0, 1)
	normal = normal.normalized()
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		var right := camera.global_basis.x.slide(Vector3.UP).normalized()
		normal = (normal + right * (1.5 if right.dot(normal) >= 0.0 else -1.5)).normalized()
	if normal.is_zero_approx():
		normal = Vector3.RIGHT
	var flight := {"node": fragment, "start": fragment.global_transform, "normal": normal, "centre": centre,
		"born": Engine.get_physics_frames(), "seconds": 0.0}
	rec.flights.append(flight)
	fragment.set_meta("warden_flight", flight)
	_move_warden_fragment(0.0, flight)
	fragment.tree_exiting.connect(_clear_warden_fragment.bind(fragment), CONNECT_ONE_SHOT)
	_warden_fragments.append(fragment)
	if not get_tree().physics_frame.is_connected(_step_warden_fragments):
		get_tree().physics_frame.connect(_step_warden_fragments)


func _step_warden_fragments() -> void:
	for fragment in _warden_fragments.duplicate():
		if not is_instance_valid(fragment):
			_warden_fragments.erase(fragment)
			continue
		var flight: Dictionary = fragment.get_meta("warden_flight")
		flight.seconds = float(Engine.get_physics_frames() - flight.born) / Engine.physics_ticks_per_second
		_move_warden_fragment(flight.seconds, flight)
		if flight.seconds >= 0.55:
			_clear_warden_fragment(fragment)
	_rest_warden_fragments()


func _clear_warden_fragment(fragment: MeshInstance3D) -> void:
	_warden_fragments.erase(fragment)
	if is_instance_valid(fragment) and not fragment.is_queued_for_deletion():
		fragment.queue_free()
	_rest_warden_fragments()


func _rest_warden_fragments() -> void:
	if _warden_fragments.is_empty() and is_inside_tree() and get_tree().physics_frame.is_connected(_step_warden_fragments):
		get_tree().physics_frame.disconnect(_step_warden_fragments)


func _move_warden_fragment(seconds: float, flight: Dictionary) -> void:
	if not is_instance_valid(flight.node):
		return
	var pose: Transform3D = flight.start
	pose.origin += flight.normal * (14.0 * seconds) + Vector3.DOWN * (18.0 * seconds * seconds)
	var turn := Basis(flight.normal.cross(Vector3.UP), seconds * 5.0)
	var offset: Vector3 = flight.centre - flight.start.origin
	pose.origin += offset - turn * offset
	pose.basis = turn * pose.basis
	flight.node.global_transform = pose
	var fx := preload("res://src/presentation/fx_library.gd")
	var box: AABB = pose * flight.node.mesh.get_aabb()
	flight.node.visible = seconds < 0.18 and fx.debris_clear(get_viewport().get_camera_3d(), box.get_center(), box.size.length() * 0.5)


# The finished body stays when its Warden dies. An authored body plays its last clips where he came down and lies there.
# A clamp has no such clip: its own parts fly apart with the death clip. The plain parts stay hidden.
func _warden_died(_at: Vector3, _scrap: int, id: int) -> void:
	var rec: Dictionary = _wardens.get(id, {})
	if rec.is_empty() or not is_instance_valid(rec.warden) or not is_instance_valid(rec.base):
		return
	_update_warden(rec)
	rec.ground = rec.warden.terrain
	rec.lies_s = rec.warden.lies_seconds()
	rec.rest = rec.warden.resting_place()
	var authored: bool = rec.get("body") != null
	var away: Vector3 = -rec.warden.flat_to_ball()
	rec.warden.hide_placeholder_body()
	if rec.lies_s <= 0.0:
		return
	var place: Node = rec.warden.get_parent() if authored else rec.warden.look_node().get_parent()
	if place != rec.warden:
		rec.base.reparent(place)
		rec.base = null
	rec.hidden.clear()
	_forget_warden(id)
	if authored:
		rec.warden = null
		rec.over = false
		rec.lain = 0.0
		rec.drop_mps = 0.0
		_fallen_wardens[id] = rec
		if rec.body_kind == "swarm":
			_burst_hive(rec, away)


# He goes once his last clip is over and he is out of the picture. A player who keeps looking sees him go behind dust.
func _step_fallen_wardens(delta: float) -> void:
	for id in _fallen_wardens.keys():
		var rec: Dictionary = _fallen_wardens[id]
		if not is_instance_valid(rec.body):
			_fallen_wardens.erase(id)
			continue
		rec.lain += delta
		if rec.has("tip_axis"):
			_tip_hive(rec)
		var box := _body_box(rec.body)
		_drop_fallen(rec, box, delta)
		if rec.has("wreck"):
			_throw_cells(rec)
		if rec.has("drones") and rec.lain >= HIVE_BURST_UNTIL_S:
			_drop_drones(rec)
		var dust_at: float = rec.lies_s - FALLEN_DUST_THICK_S
		# One that lies for good only goes with the stage.
		if is_inf(rec.lies_s):
			continue
		if rec.lain >= rec.lies_s or (rec.over and not rec.has("dust") and not _in_picture(box)):
			rec.body.queue_free()
			_fallen_wardens.erase(id)
		elif rec.lain >= dust_at and not rec.has("dust"):
			rec.dust = _fallen_dust(rec.body)


func _burst_hive(rec: Dictionary, away: Vector3) -> void:
	rec.queue = []
	if rec.get("zinc", false):
		# The ring that goes with the last piece is still on him: the last blow is what fells him.
		if rec.lost.size() == WARDEN_BODIES.swarm.shed_rings.size():
			rec.lost.pop_back()
		rec.cells = _wreck_cells(rec.skeleton, rec.lost)
		rec.lost = []
		_edge.visible = false
		rec.wreck.fell(away.normalized() if away.length() > 0.1 else Vector3.RIGHT)
	for player: AnimationPlayer in rec.players:
		player.play(WARDEN_BODY_FINAL.swarm, HIVE_BURST_BLEND_S)
	var skel: Skeleton3D = rec.skeleton
	var lamps := range(skel.get_bone_count()).filter(func(bone): return skel.get_bone_name(bone).begins_with("Seam"))
	lamps.sort_custom(func(a, b): return skel.get_bone_global_rest(a).origin.y > skel.get_bone_global_rest(b).origin.y)
	rec.lamps = lamps
	rec.drones = []
	for flock: Skeleton3D in rec.body.find_children("*", "Skeleton3D", true, false):
		for bone in flock.get_bone_count():
			if flock.get_bone_name(bone).begins_with("Drone"):
				rec.drones.append({"flock": flock, "bone": bone})
	rec.tip_axis = away.normalized() if away.length() > 0.1 else Vector3.RIGHT
	burst_paint(rec.materials.ancient_enamel, rec.get("zinc", false))
	rec.heat = rec.materials.ancient_enamel.emission_energy_multiplier
	# The crown's pods share one glowing material. Each goes dark in its turn.
	rec.pods = rec.body.find_children("*", "MeshInstance3D", true, false).filter(func(part): return part.material_override is StandardMaterial3D and part.material_override.emission_enabled)
	rec.stood = rec.body.global_basis


# Nothing carries them any more: without this they would hang in the air where his clip stopped.
func _drop_drones(rec: Dictionary) -> void:
	var since: float = rec.lain - HIVE_BURST_UNTIL_S
	var left := 1.0 - smoothstep(0.0, HIVE_DRONES_GONE_S, since)
	for drone: Dictionary in rec.drones:
		var flock: Skeleton3D = drone.flock
		if left <= 0.0:
			flock.set_bone_pose_scale(drone.bone, Vector3.ZERO)
			continue
		if not drone.has("from"):
			drone.from = flock.global_transform * flock.get_bone_global_pose(drone.bone)
		var at: Transform3D = drone.from
		at.origin.y -= 0.5 * FALLEN_GRAVITY * since * since
		at.basis = at.basis.scaled(Vector3.ONE * left)
		flock.set_bone_global_pose(drone.bone, flock.global_transform.affine_inverse() * at)
	if left <= 0.0:
		if rec.has("wreck"):
			for drone: Dictionary in rec.drones:
				drone.flock.visible = false
		rec.erase("drones")


static func burst_paint(enamel: StandardMaterial3D, zinc := false) -> void:
	if zinc:
		enamel.albedo_color = WardenIron.ZINC_BURNT
		return
	enamel.vertex_color_use_as_albedo = false
	enamel.albedo_color = HIVE_ASH


# A player who rolls through him sees the way, not his side or his inside. The ink round him has no
# such fade, so it goes as the lens comes near.
func _clear_lens(rec: Dictionary) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera != null and rec.has("wreck"):
		shade_wreck(rec, camera)
	if camera == null or rec.has("open"):
		return
	if not _body_box(rec.body).grow(HIVE_LENS_M.y).has_point(camera.global_position):
		return
	rec.open = true
	var faded := {}
	for part: MeshInstance3D in rec.body.find_children("*", "MeshInstance3D", true, false):
		# The see-through list would paint its own fade over this one.
		part.remove_from_group(HordeCover.HULL_GROUP)
		if part.material_override is StandardMaterial3D:
			part.material_override = _lens_faded(part.material_override)
			continue
		for i in part.mesh.get_surface_count():
			var paint := part.get_active_material(i) as StandardMaterial3D
			if paint == null:
				continue
			if not faded.has(paint):
				faded[paint] = _lens_faded(paint)
			Palette.override_surface(part, i, faded[paint])
	# What still dims him must reach the paint he now wears.
	for slot in rec.materials:
		rec.materials[slot] = faded.get(rec.materials[slot], rec.materials[slot])


# Where he is clear his shadow is, too. It would lie over the ball's own.
static func shade_wreck(rec: Dictionary, lens: Camera3D) -> void:
	var box := _body_box(rec.body)
	var off := lens.global_position.distance_to(lens.global_position.clamp(box.position, box.end))
	rec.wreck.shade(smoothstep(HIVE_LENS_M.x + 1.0, HIVE_LENS_M.y + 2.0, off))


static func _lens_faded(paint: StandardMaterial3D) -> StandardMaterial3D:
	var faded := paint.duplicate() as StandardMaterial3D
	faded.next_pass = null
	Palette.fade_scenery(faded)
	faded.distance_fade_min_distance = HIVE_LENS_M.x
	faded.distance_fade_max_distance = HIVE_LENS_M.y
	return faded


func _tip_hive(rec: Dictionary) -> void:
	var share := clampf(rec.lain / HIVE_TIP_S, 0.0, 1.0)
	if rec.has("wreck"):
		rec.wreck.tip(share)
	else:
		rec.body.global_basis = Basis(rec.tip_axis, HIVE_TIP * share * share) * rec.stood
	for player: AnimationPlayer in rec.players:
		if player.is_playing() and rec.lain >= HIVE_BURST_UNTIL_S:
			player.pause()
	var out := clampf(rec.lain / HIVE_LAMPS_OUT_S, 0.0, 1.0)
	# His clip has stopped by the time the last ones go out, so nothing else would do it.
	_seams_out(rec)
	rec.materials.ancient_enamel.emission_energy_multiplier = FlashGuard.emit(rec.heat * (1.0 - out))
	for i in rec.pods.size():
		if out * rec.pods.size() >= i + 1 and is_instance_valid(rec.pods[i]) and rec.pods[i].material_override.emission_enabled:
			var dark := rec.pods[i].material_override.duplicate() as StandardMaterial3D
			dark.emission_enabled = false
			dark.albedo_color = dark.albedo_color.lerp(Palette.CHARCOAL, HIVE_POD_DULL)
			rec.pods[i].material_override = dark
	if out >= 1.0:
		rec.materials.ancient_light.emission_energy_multiplier = 0.0
		rec.materials.ancient_light.albedo_color = Palette.CHARCOAL
	_clear_lens(rec)
	rec.over = rec.lain >= HIVE_LIES_OVER_S


# A Warden that died in the air comes down onto the ground, or to the bottom of the water. Over the open sky he falls on.
func _drop_fallen(rec: Dictionary, box: AABB, delta: float) -> void:
	var at := box.get_center()
	var floor_y: float = rec.ground.height(at.x, at.z)
	if rec.rest.is_valid():
		if not rec.has("struck_at"):
			rec.struck_at = at
		var spot: Vector3 = rec.rest.call(rec.struck_at)
		var on: Vector3 = rec.struck_at.lerp(spot, smoothstep(0.0, HIVE_THROWN_S, rec.lain))
		rec.body.global_position += (on - at) * Vector3(1, 0, 1)
		floor_y = maxf(rec.ground.height(on.x, on.z), spot.y)
	var gap := box.position.y - floor_y if floor_y >= ctx.terrain.map().sky_below() else INF
	if rec.has("wreck"):
		gap = rec.wreck.gap(floor_y) if is_finite(gap) else INF
		_lie_down(rec, gap, at, floor_y)
	elif rec.has("tip_axis"):
		gap += HIVE_SUNK_M
	if gap <= 0.0:
		rec.drop_mps = 0.0
		if rec.has("tip_axis"):
			rec.body.global_position.y -= gap
		return
	rec.drop_mps += FALLEN_GRAVITY * delta
	rec.body.global_position.y -= minf(gap, rec.drop_mps * delta)


static func _body_box(body: Node3D) -> AABB:
	var box := AABB(body.global_position, Vector3.ZERO)
	for part: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		if part.is_visible_in_tree():
			box = box.merge(part.global_transform * part.get_aabb())
	return box


func _in_picture(box: AABB) -> bool:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return false
	for side: Plane in camera.get_frustum():
		if side.distance_to(box.get_support(-side.normal)) > 0.0:
			return false
	return true


# The machines' own puff, wide enough for a whole Warden.
func _fallen_dust(body: Node3D) -> GPUParticles3D:
	var fx := preload("res://src/presentation/fx_library.gd")
	var box := _body_box(body)
	var width := box.get_longest_axis_size()
	var dust := fx.build("steam_puff")
	var how: ParticleProcessMaterial = dust.process_material.duplicate()
	how.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	how.emission_box_extents = box.size * 0.45
	how.spread = 80.0
	how.gravity = Vector3.ZERO
	how.scale_min = width * 0.35
	how.scale_max = width * 0.6
	dust.process_material = how
	dust.name = "FallenWardenDust"
	dust.amount = FALLEN_DUST_PUFFS
	dust.lifetime = FALLEN_DUST_S
	dust.visibility_aabb = AABB(box.size * -0.5, box.size).grow(width)
	body.get_parent().add_child(dust)
	fx.fire(dust, "steam_puff", "", FALLEN_DUST_PUFFS, box.get_center(), Palette.SANDSTONE)
	# The library starts it in a way that keeps `finished` from coming, so the clock takes it away.
	dust.create_tween().tween_callback(dust.queue_free).set_delay(FALLEN_DUST_S)
	return dust


func _clear_fallen_wardens() -> void:
	for rec in _fallen_wardens.values():
		if is_instance_valid(rec.body):
			rec.body.queue_free()
	_fallen_wardens.clear()


func _forget_warden(id: int) -> void:
	if _wardens.has(id):
		var rec: Dictionary = _wardens[id]
		_update_warden_chunks(rec)
		_restore_warden(rec, rec.warden.fight() == "posture" and rec.warden.chunks_left() == 0)
		if rec.has("wreck") and not _wardens.values().any(func(other: Dictionary) -> bool: return other != rec and other.has("wreck")):
			_edge.visible = false
		_wardens.erase(id)


func _restore_warden(rec: Dictionary, keep_flights := false) -> void:
	if not keep_flights:
		for flight in rec.flights:
			if is_instance_valid(flight.node):
				_clear_warden_fragment(flight.node)
	if not _mast.is_empty() and is_instance_valid(rec.warden) and _mast.owner == rec.warden.get_instance_id():
		_restore_mast()
	for item in rec.hidden:
		if is_instance_valid(item.mesh):
			item.mesh.layers = item.layers
			item.mesh.cast_shadow = item.shadow
	if is_instance_valid(rec.warden):
		rec.warden.remove_cracks(rec.cracks)
	if is_instance_valid(rec.base):
		rec.base.queue_free()


func _dress_mast(warden) -> void:
	if not is_inside_tree() or not is_instance_valid(warden) or not warden.is_inside_tree():
		return
	if ctx == null or ctx.flow == null or ctx.flow.warden != warden or not _wardens.has(warden.get_instance_id()):
		return
	if not _mast.is_empty() and _mast.owner == warden.get_instance_id():
		return
	_restore_mast()
	var beacon = ctx.flow.beacon
	if not is_instance_valid(beacon):
		return
	if beacon.clamp_seat() != null:
		_clamp_lantern(warden, beacon.clamp_seat())
		return
	for child in beacon.get_children():
		if not child is MeshInstance3D or not child.mesh is CylinderMesh:
			continue
		var cylinder: CylinderMesh = child.mesh
		if not is_equal_approx(cylinder.height, beacon.MAST_HEIGHT):
			continue
		var centre: Vector3 = child.to_local(warden.family_point_at())
		if Vector2(centre.x, centre.z).length() > 0.001 or not child.global_basis.get_scale().is_equal_approx(Vector3.ONE):
			return
		var low := centre.y - 1.45
		var high := centre.y + 1.45
		var half := cylinder.height * 0.5
		if low <= -half or high >= half:
			return
		var support := Node3D.new()
		support.name = "HeroMastSupport"
		child.add_child(support)
		_mast = {"owner": warden.get_instance_id(), "mesh": child, "root": support, "layers": child.layers, "shadow": child.cast_shadow}
		for span in [Vector2(-half, low), Vector2(high, half)]:
			var segment := PropMeshes.fluted_plume_column(_mast_radius(cylinder, span.x), _mast_radius(cylinder, span.y), span.y - span.x)
			var visual := _mast_visual(segment, support, child)
			visual.position.y = (span.x + span.y) * 0.5
		for side in [-1.0, 1.0]:
			var points := [Vector3(side * _mast_radius(cylinder, low), low, 0), Vector3(side * 1.5, centre.y - 0.8, 0), Vector3(side * 1.5, centre.y + 0.8, 0), Vector3(side * _mast_radius(cylinder, high), high, 0)]
			for i in 3:
				var start: Vector3 = points[i]
				var end: Vector3 = points[i + 1]
				var beam := PropMeshes.bevel_prop_box(Vector3(0.12, start.distance_to(end), 0.12))
				var visual := _mast_visual(beam, support, child)
				visual.position = (start + end) * 0.5
				visual.rotation.z = -atan2(end.x - start.x, end.y - start.y)
		child.layers = 0
		child.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return


func _clamp_lantern(warden, seat: Node3D) -> void:
	if warden.global_position.distance_to(seat.global_position) > 0.01:
		return
	_mast = {"owner": warden.get_instance_id(), "mesh": null, "root": null, "seat": seat}


func _mast_radius(cylinder: CylinderMesh, height: float) -> float:
	return lerpf(cylinder.bottom_radius, cylinder.top_radius, (height + cylinder.height * 0.5) / cylinder.height)


func _mast_visual(mesh: Mesh, parent: Node3D, original: MeshInstance3D) -> MeshInstance3D:
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.material_override = original.material_override
	visual.layers = original.layers
	visual.cast_shadow = original.cast_shadow
	parent.add_child(visual)
	return visual


func _restore_mast() -> void:
	if _mast.is_empty():
		return
	if is_instance_valid(_mast.mesh):
		_mast.mesh.layers = _mast.layers
		_mast.mesh.cast_shadow = _mast.shadow
	if is_instance_valid(_mast.root):
		_mast.root.get_parent().remove_child(_mast.root)
		_mast.root.queue_free()
	_mast.clear()


var _cutaway_rev := 0


func _ensure_cutaway_rider_ink(acc_node: Node, rec := {}) -> void:
	var new_meshes: Array = []
	var child_count := acc_node.get_child_count()
	var prev_n := int(rec.get("cutaway_n", -1))
	if rec.get("cutaway_acc") == acc_node and prev_n == child_count and int(rec.get("cutaway_rev", -1)) == _cutaway_rev:
		return
	elif rec.get("cutaway_acc") == acc_node and prev_n >= 0 and prev_n < child_count and int(rec.get("cutaway_rev", -1)) == _cutaway_rev:
		for ci in range(prev_n, child_count):
			var child := acc_node.get_child(ci)
			if child is MeshInstance3D:
				new_meshes.append(child)
			else:
				new_meshes.append_array(child.find_children("*", "MeshInstance3D", true, false))
		rec["cutaway_n"] = child_count
	else:
		new_meshes = acc_node.find_children("*", "MeshInstance3D", true, false)
		rec["cutaway_acc"] = acc_node
		rec["cutaway_n"] = child_count
		rec["cutaway_rev"] = _cutaway_rev
	for node in new_meshes:
		if not is_instance_valid(node):
			continue
		var mi := node as MeshInstance3D
		var sm := mi.material_override as ShaderMaterial
		if sm == null:
			continue
		if sm.next_pass == null and not mi.has_meta("_cutaway_ink_done"):
			mi.set_meta("_cutaway_ink_done", true)
			InkOutline.apply(mi, "pilot")
