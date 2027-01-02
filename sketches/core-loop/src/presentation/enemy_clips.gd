extends Node

const Thunder := preload("res://src/core/thunder.gd")
const AppShell := preload("res://src/core/app_shell.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")
const ImpactLook := preload("res://src/combat/impact_look.gd")
const ContactHold := preload("res://src/core/contact_hold.gd")
const OffShift := preload("res://src/combat/off_shift.gd")
const WindupPoses := preload("res://src/presentation/windup_poses.gd")
const TelegraphRecord := preload("res://src/combat/telegraph_record.gd")
const MachineBody := preload("res://src/presentation/machine_body.gd")


const DIR := "res://assets/models/world_one/clips/"
const DIR_W2 := "res://assets/models/world_two/clips/"
const DIR_W3 := "res://assets/models/world_three/clips/"
const DIR_BOSSES := "res://assets/models/bosses/clips/"
const DIR_ROGUES := "res://assets/models/rogues/clips/"
const W2_CLIP_KINDS := ["burrower", "drill_crew", "lamp_swarm", "pit_jaw", "prop_crew"]
const W3_CLIP_KINDS := ["line_cutter", "anchor_crew", "kite_drone", "ballast_heavy", "gap_net"]
const BOSS_CLIP_KINDS := ["warden", "mind_hand"]
const ROGUE_CLIP_KINDS := ["rogue_crane", "rogue_skip", "rogue_tender"]
const CLIPS := ["idle", "move", "windup", "attack", "hit", "death"]
const BLEND := 0.15
# How long a move takes over from the one before it. A warning starts where its clock says, and a blow that it takes itself
# shows at once. Its own blow is about half there in the first tick, so it still lands with its hit.
const BLENDS := {"windup": 0.0, "attack": 0.04, "hit": 0.0, "death": 0.0}
# A part that turns less than this into a blow goes there at once.
const JUMP := deg_to_rad(20.0)
const HIT_RELEASE := 0.125
const MOVE_MIN := 0.8
const JOINT_PREFIX := "Clip_"
const PROCEDURAL_IDLE_LENGTH := 1.6
const PROCEDURAL_MOVE_LENGTH := 0.6
const PROCEDURAL_ATTACK_LENGTH := 0.34
const PROCEDURAL_HIT_LENGTH := 0.24
const PROCEDURAL_DEATH_LENGTH := 0.38

const ROWS := {
	"chaser": {"stride": 2.2, "parts": {"body": ["ChaserBody/ChaserBody"], "fin": ["ChaserBody/ChaserFin"],
		"claws": ["ChaserBody/ChaserClaws"]}},
	"lobber": {"stride": 1.6, "parts": {"body": ["LobberBody"], "barrel": ["LobberBody/Carriage/LobberBarrel"], "bulb": ["LobberBulb"]}},
	"mag_trapper": {"stride": 1.8, "parts": {"cart": ["MagTrapperBody/Cart"], "stack": ["MagTrapperBody/MagStack"]}},
	"plated_brute": {"stride": 1.5, "attack_plant": "body", "parts": {"body": ["BruteBody", "BrutePlates", "BruteEars"]},
		"bones": {"feet": ["Skeleton3D", "BruteFeet", "prs"], "pad_l": ["Skeleton3D", "SlamPadLeft", "s"],
			"pad_r": ["Skeleton3D", "SlamPadRight", "s"]}},
	"winch_drone": {"stride": 2.4, "parts": {"body": ["WinchBody"], "drum": ["WinchBody/WinchDrum"], "rotor": ["WinchBody/WinchRotor"]}},
	"jolt_layer": {"stride": 1.8, "parts": {"body": ["JoltBody"], "coil": ["JoltCoil"]}},
	"hooker": {"stride": 1.8, "parts": {"body": ["HookerBody/Body"], "harpoon": ["HookerBody/HookerHarpoon"]}},
	"ramp_flipper": {"stride": 1.8, "parts": {"body": ["RampBody"]}},
	"boom_tender": {"stride": 2.4, "parts": {"hull": ["BoomTenderBody/TenderHull"], "reel": ["BoomTenderBody/TenderReel"],
		"boom": ["BoomTenderBody/Boom"]}},
	"netcaster": {"stride": 1.8, "parts": {"body": ["NetcasterBody/Body", "NetcasterNet"]}},
	"bola_thrower": {"stride": 1.8, "parts": {"body": ["BolaThrowerBody"], "bola": ["BolaLoop"]}},
	"swatter": {"stride": 1.8, "parts": {"body": ["SwatterBody"], "paddle": ["SwatterPaddle"]}},
	"catch_trap": {"stride": 1.6, "parts": {"body": ["CatchBody"], "cup": ["CatchCup"]}},
	"deflector": {"stride": 1.8, "parts": {"body": ["DeflectorBody/Body"], "dish": ["DeflectorBody/DishWall"]}},
	"gyro_jammer": {"stride": 1.8, "parts": {"body": ["GyroBody"], "aerial": ["GyroAerial"]}},
	"dispatcher": {"stride": 1.6, "parts": {
		"body": [
			["enemy_dispatcher/Dispatcher/DispatcherRig/Skeleton3D/DispatcherBody", "DispatcherBody"],
			["enemy_dispatcher/Dispatcher/DispatcherRig/Skeleton3D/DispatcherSignal", "DispatcherSignal"],
		],
		"radar": [["enemy_dispatcher/Dispatcher/DispatcherRig/Skeleton3D/DispatcherRadar", "DispatcherRadar"]],
	}},
	"foreman": {"stride": 1.8, "parts": {
		"body": [
			["enemy_foreman/Foreman/ForemanRig/Skeleton3D/ForemanBody", "ForemanBody"],
			["enemy_foreman/Foreman/ForemanRig/Skeleton3D/ForemanSignal", "ForemanSignal"],
		],
		"hand": [["enemy_foreman/Foreman/ForemanRig/Skeleton3D/ForemanHand", "ClockSpindle/ForemanHand"]],
	}},
	"linker": {"stride": 1.8, "parts": {
		"body": [["LinkerModel/Linker/LinkerRig/Skeleton3D/LinkerBody", "LinkerModel/LinkerRig/Skeleton3D/LinkerBody"]],
		"cable": [["LinkerModel/Linker/LinkerRig/Skeleton3D/LinkerCable", "LinkerModel/LinkerRig/Skeleton3D/LinkerCable"]],
		"dish": [["LinkerModel/Linker/LinkerRig/Skeleton3D/LinkerDish", "LinkerModel/LinkerRig/Skeleton3D/LinkerDish"]],
	}},
	"miniboss": {"stride": 2.4, "parts": {"hull": ["MinibossHull"], "armour": ["MinibossArmour"], "core": ["MinibossCore"]},
		"bones": {"fist_l": ["Skeleton3D", "MinibossFistLeft", "prs"], "fist_r": ["Skeleton3D", "MinibossFistRight", "prs"],
			"halo": ["Skeleton3D", "MinibossHalo", "prs"]}},
	"reactor_relic": {"stride": 1.6, "clips_id": "reactor", "parts": {"body": ["ReactorAssembly/ReactorBody"],
		"stack": ["ReactorAssembly/ReactorStacks"]}},
	"splitter": {"stride": 1.8, "parts": {
		"body": [["enemy_splitter/Splitter/SplitterRig/Skeleton3D/SplitterBody", "SplitterBody"]],
		"seams": [["enemy_splitter/Splitter/SplitterRig/Skeleton3D/SplitterSeams", "SplitterSeams"]],
	}},
	"swarm_remnant": {"stride": 2.2, "parts": {"body": ["Slab/RemnantBody"], "seam": ["Slab/RemnantSeam"]}},
	"vault": {"stride": 1.6, "parts": {"body": ["VaultBody"], "plating": ["VaultPlating"], "lamp": ["VaultLamp"]}},
	"burrower": {"stride": 1.8, "parts": {"body": ["BurrowBody"]}},
	"drill_crew": {"stride": 1.6, "parts": {"body": ["DrillCrewBody"], "bit": ["DrillBit"], "plate": ["DrillPlate"]}},
	"lamp_swarm": {"stride": 1.8, "parts": {"body": ["enemy_lamp_swarm/LampSwarm/LampCrewBody"], "rig": ["enemy_lamp_swarm/LampSwarm/LampRig"]}},
	"pit_jaw": {"stride": 1.6, "parts": {"frame": ["PitJawFrame"], "jaw_a": ["PitJawPivot/PitJawA"], "jaw_b": ["PitJawPivot/PitJawB"]}},
	"prop_crew": {"stride": 1.6, "parts": {"body": ["PropCrewBody"], "shore": ["PropShore"]}},
	"line_cutter": {"stride": 2.0, "parts": {"body": ["CutterCrewBody"], "arm": ["ThrowArm"], "disc": ["CutterDisc"]}},
	"anchor_crew": {"stride": 1.6, "parts": {"body": ["AnchorCrewBody", "AnchorWorkingTools"], "reel": ["DeckReel"]},
		"bones": {"head": ["Skeleton3D", "AnchorHead", "rs"], "clutch": ["Skeleton3D", "WinchClutch", "rs"]}},
	"kite_drone": {"stride": 2.4, "parts": {"pod": ["KiteCrewPod", "KiteSail"], "chin": ["DiveChin"]},
		"bones": {"wing_l": ["Skeleton3D", "KiteWingLeft", "rs"], "wing_r": ["Skeleton3D", "KiteWingRight", "rs"]}},
	"ballast_heavy": {"stride": 1.5, "parts": {"body": ["BallastBody"], "brakes": ["BallastBrakes"]}},
	"gap_net": {"stride": 1.8, "parts": {"post": ["GapNetPost"], "batten": ["GapNetBatten"]}},
	"warden": {"stride": 2.0, "parts": {
		"body": ["../WardenLook/WardenCollar", "../WardenLook/WardenDeck"],
		"jaws": ["../WardenLook/Jaws"],
		"core": ["../WardenLook/ReactorVentCore"],
		"kit": ["../WardenKit"],
	}},
	"mind_hand": {"stride": 2.0, "parts": {"body": ["MindHandModel"]}},
	"splitter_pod": {"stride": 1.6, "parts": {
		"body": [["PodBody/SplitterPiece/SplitterPieceRig/Skeleton3D/SplitterPieceBody", "PodBody/SplitterPieceBody"]],
		"glow": [["PodBody/SplitterPiece/SplitterPieceRig/Skeleton3D/SplitterPieceGlow", "PodBody/SplitterPieceGlow"]],
	}},
	"rogue_crane": {"stride": 2.0, "parts": {
		"hull": [["RogueBody/gate_crane/GateCrane/GateCranePose/Skeleton3D/GateCraneHull", "RogueBody/GateCrane/GateCranePose/Skeleton3D/GateCraneHull"]],
		"armour": [["RogueBody/gate_crane/GateCrane/GateCranePose/Skeleton3D/GateCraneArmour", "RogueBody/GateCrane/GateCranePose/Skeleton3D/GateCraneArmour"]],
		"core": [["RogueBody/gate_crane/GateCrane/GateCraneCore", "RogueBody/GateCrane/GateCraneCore"]],
	}},
	"rogue_skip": {"stride": 2.0, "parts": {
		"hull": [["RogueBody/haul_skip/HaulSkip/HaulSkipPose/Skeleton3D/HaulSkipHull", "RogueBody/HaulSkip/HaulSkipPose/Skeleton3D/HaulSkipHull"]],
		"armour": [["RogueBody/haul_skip/HaulSkip/HaulSkipPose/Skeleton3D/HaulSkipArmour", "RogueBody/HaulSkip/HaulSkipPose/Skeleton3D/HaulSkipArmour"]],
		"core": [["RogueBody/haul_skip/HaulSkip/HaulSkipCore", "RogueBody/HaulSkip/HaulSkipCore"]],
	}},
	"rogue_tender": {"stride": 2.0, "parts": {
		"hull": [["RogueBody/cable_tender/CableTender/CableTenderPose/Skeleton3D/CableTenderHull", "RogueBody/CableTender/CableTenderPose/Skeleton3D/CableTenderHull"]],
		"armour": [["RogueBody/cable_tender/CableTender/CableTenderPose/Skeleton3D/CableTenderArmour", "RogueBody/CableTender/CableTenderPose/Skeleton3D/CableTenderArmour"]],
		"core": [["RogueBody/cable_tender/CableTender/CableTenderCore", "RogueBody/CableTender/CableTenderCore"]],
	}},
}

const PROCEDURAL_ROWS := {
	"burrower": {"stride": 2.0, "idle": "breathe", "move": "skitter", "wind": [10.0, 0.0, 0.0, 0.86, 3.0],
		"attack": [-14.0, 0.0, 0.0, 1.18], "death": "collapse"},
	"drill_crew": {"stride": 1.6, "idle": "tick", "move": "stomp", "wind": [14.0, 0.0, -6.0, 0.88, 3.2],
		"attack": [-12.0, 0.0, 8.0, 1.12], "death": "collapse"},
	"lamp_swarm": {"stride": 2.2, "idle": "hover", "move": "bank", "wind": [10.0, 6.0, 0.0, 1.12, 2.4],
		"attack": [-8.0, -6.0, 0.0, 0.90], "death": "pop"},
	"prop_crew": {"stride": 1.7, "idle": "sway", "move": "stomp", "wind": [12.0, -5.0, 0.0, 0.88, 2.6],
		"attack": [-14.0, 5.0, 0.0, 1.12], "death": "collapse"},
	"pit_jaw": {"stride": 1.8, "idle": "tick", "move": "skitter", "wind": [-8.0, 0.0, 0.0, 0.82, 3.0],
		"attack": [12.0, 0.0, 0.0, 1.20], "death": "pop"},
	"line_cutter": {"stride": 1.9, "idle": "bob", "move": "waddle", "wind": [10.0, 8.0, 26.0, 0.92, 2.8],
		"attack": [-10.0, -8.0, -24.0, 1.08], "death": "scatter"},
	"anchor_crew": {"stride": 1.5, "idle": "sway", "move": "stomp", "wind": [14.0, -6.0, 12.0, 0.88, 2.6],
		"attack": [-12.0, 6.0, -14.0, 1.10], "death": "collapse"},
	"kite_drone": {"stride": 2.6, "idle": "hover", "move": "bank", "wind": [18.0, 0.0, 0.0, 1.12, 2.5],
		"attack": [-22.0, 0.0, 0.0, 0.86], "death": "spin_down"},
	"ballast_heavy": {"stride": 1.4, "idle": "breathe", "move": "stomp", "wind": [16.0, 0.0, 0.0, 1.14, 3.0],
		"attack": [-20.0, 0.0, 0.0, 0.82], "death": "collapse"},
	"gap_net": {"stride": 1.8, "idle": "sway", "move": "waddle", "wind": [8.0, 5.0, 0.0, 1.10, 3.2],
		"attack": [-8.0, -5.0, 0.0, 0.92], "death": "scatter"},
	"miniboss": {"stride": 1.6, "idle": "breathe", "move": "stomp", "wind": [-10.0, 0.0, 0.0, 0.84, 2.8],
		"attack": [12.0, 0.0, 0.0, 1.16], "death": "scatter"},
	"vault": {"stride": 1.8, "idle": "tick", "move": "stomp", "wind": [6.0, 0.0, 0.0, 0.94, 1.8],
		"attack": [-6.0, 0.0, 0.0, 1.06], "death": "collapse"},
	"warden": {"stride": 2.0, "idle": "breathe", "move": "hover", "wind": [10.0, 0.0, 0.0, 1.12, 2.4],
		"attack": [-10.0, 0.0, 0.0, 0.88], "death": "spin_down"},
	"linker": {"stride": 1.8, "idle": "sway", "move": "waddle", "wind": [6.0, 6.0, 0.0, 1.04, 1.8],
		"attack": [-6.0, -6.0, 0.0, 0.96], "death": "collapse"},
	"foreman": {"stride": 1.8, "idle": "tick", "move": "stomp", "wind": [8.0, 0.0, 0.0, 1.06, 2.0],
		"attack": [-8.0, 0.0, 0.0, 0.94], "death": "collapse"},
	"reactor_relic": {"stride": 1.8, "idle": "breathe", "move": "hover", "wind": [0.0, 0.0, 0.0, 1.14, 2.6],
		"attack": [0.0, 0.0, 0.0, 0.86], "death": "collapse"},
	"swarm_remnant": {"stride": 2.4, "idle": "hover", "move": "bank", "wind": [-12.0, 0.0, 0.0, 0.88, 2.6],
		"attack": [16.0, 0.0, 0.0, 1.14], "death": "pop"},
	"mind_hand": {"stride": 2.0, "idle": "sway", "move": "hover", "wind": [10.0, 0.0, 0.0, 1.12, 2.2],
		"attack": [-12.0, 0.0, 0.0, 0.90], "death": "spin_down"},
	"dispatcher": {"stride": 1.8, "idle": "tick", "move": "stomp", "wind": [14.0, 0.0, 0.0, 0.88, 2.4],
		"attack": [-14.0, 0.0, 0.0, 1.14], "death": "collapse"},
	"splitter": {"stride": 1.8, "idle": "breathe", "move": "waddle", "wind": [0.0, 0.0, 0.0, 1.16, 2.5],
		"attack": [0.0, 0.0, 0.0, 0.84], "death": "pop"},
	"splitter_pod": {"stride": 1.6, "idle": "bob", "move": "skitter", "wind": [0.0, 0.0, 0.0, 1.20, 3.0],
		"attack": [0.0, 0.0, 0.0, 0.80], "death": "pop"},
	"rogue_crane": {"stride": 2.0, "idle": "tick", "move": "stomp", "wind": [10.0, 6.0, 20.0, 1.08, 2.2],
		"attack": [-10.0, -6.0, -20.0, 0.92], "death": "spin_down"},
	"rogue_skip": {"stride": 2.0, "idle": "tick", "move": "stomp", "wind": [-12.0, 0.0, 0.0, 0.88, 2.2],
		"attack": [10.0, 0.0, 0.0, 1.12], "death": "collapse"},
	"rogue_tender": {"stride": 2.0, "idle": "tick", "move": "stomp", "wind": [10.0, 6.0, 16.0, 1.06, 2.2],
		"attack": [-10.0, -6.0, -16.0, 0.94], "death": "spin_down"},
}

static var headless := false
static var _libraries := {}

var kind := ""
var enemy: Node3D
var lib: Dictionary
var clip := ""
var clip_time := 0.0
var _procedural := false
var _proc_row: Dictionary = {}
var _proc_joint: Node3D
var _proc_pose := Transform3D.IDENTITY
var _proc_from := Transform3D.IDENTITY
var _joints: Array = []
var _bones: Array = []
var _poses: Array = []
var _from: Array = []
var _loc_pos := PackedVector3Array()
var _loc_rot: Array[Quaternion] = []
var _loc_scl := PackedVector3Array()
var _globals: Array[Transform3D] = []
var _deltas: Array[Transform3D] = []
var _is_char_body := false
var _has_windup_run := false
# Whether the machine can stay down in the first moment of its strike for a while; it rises when it lets go of it.
var _has_strike_held := false
var _stride := 2.0
var _attack_plant := -1
var _load_joints: Array[WindupPoses.LoadJoint] = []
var _sampled_render_frame := -1
var _blend_left := 0.0
var _blend_s := BLEND
var _fresh := false
var _at_once := PackedByteArray()
# The time this tick covers. In a big crowd one tick stands for two.
var _step_s := 0.0
var _idle_clock := 0.0
var _rolled := 0.0
var _last_at := Vector3.INF
var _strike_age := -1.0
var _hit_age := -1.0
var _contact_hold := 0.0
var _contact_at := Vector3.ZERO
var _dying := false
var _death_age := 0.0
var _split_at := INF
var _wreck := {}
var _split := false
var _death_direction := Vector3.ZERO
var _holder: Node3D
var _hulk: Dictionary
var _launch_from: Vector3
var _launch_basis: Basis
var _falls_to := Vector3.ZERO
var _folded := 0.0
var _launch_height := 0.0
var _stay := {}
var _resting := -1.0
var _whole_s := 0.0
var _turned := 0.0
var _settled := 0.0
var _off_shift: Node3D
var _machine: Node3D


static func active() -> bool:
	return headless or not AppShell.headless()


static func reset_for_tests() -> void:
	headless = false
	_libraries.clear()


static func path_for(kind_name: String) -> String:
	var row: Dictionary = ROWS.get(kind_name, {})
	var clips_id := String(row.get("clips_id", kind_name))
	if kind_name in W2_CLIP_KINDS:
		return DIR_W2 + clips_id + "_clips.glb"
	if kind_name in W3_CLIP_KINDS:
		return DIR_W3 + clips_id + "_clips.glb"
	if kind_name in BOSS_CLIP_KINDS:
		return DIR_BOSSES + clips_id + "_clips.glb"
	if kind_name in ROGUE_CLIP_KINDS:
		return DIR_ROGUES + clips_id + "_clips.glb"
	return DIR + clips_id + "_clips.glb"


static func resolve_part(pivot: Node3D, spec: Variant) -> Node3D:
	return _resolve_part(pivot, spec)


static func _resolve_part(pivot: Node3D, spec: Variant) -> Node3D:
	if spec is Array:
		for candidate in spec:
			var found := pivot.get_node_or_null(NodePath(String(candidate))) as Node3D
			if found != null:
				return found
		return null
	return pivot.get_node_or_null(NodePath(String(spec))) as Node3D


static func has_clips(kind_name: String) -> bool:
	return ROWS.has(kind_name) and ResourceLoader.exists(path_for(kind_name))


static func has_procedural(kind_name: String) -> bool:
	return PROCEDURAL_ROWS.has(kind_name) or ROWS.has(kind_name)


static func supports_kind(kind_name: String) -> bool:
	return has_clips(kind_name) or has_procedural(kind_name) or MachineBody.built(kind_name)


static func library(kind_name: String) -> Dictionary:
	if _libraries.has(kind_name):
		return _libraries[kind_name]
	var found := {}
	if has_clips(kind_name):
		var scene := (load(path_for(kind_name)) as PackedScene).instantiate()
		var skeleton := scene.find_child("Skeleton3D", true, false) as Skeleton3D
		var player := scene.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if skeleton != null and player != null:
			var bones := []
			var index := {}
			for i in skeleton.get_bone_count():
				bones.append({"name": skeleton.get_bone_name(i), "parent": skeleton.get_bone_parent(i), "rest": skeleton.get_bone_rest(i)})
				index[skeleton.get_bone_name(i)] = i
			var anims := {}
			for clip_name in CLIPS:
				if not player.has_animation(clip_name):
					continue
				var anim := player.get_animation(clip_name)
				var tracks := []
				var track_bones := PackedInt32Array()
				var track_types := PackedInt32Array()
				var track_ids := PackedInt32Array()
				for t in anim.get_track_count():
					var bone_name := String(anim.track_get_path(t).get_concatenated_subnames())
					if index.has(bone_name):
						var bi := int(index[bone_name])
						var bt := anim.track_get_type(t)
						tracks.append([bi, bt, t])
						track_bones.append(bi)
						track_types.append(bt)
						track_ids.append(t)
				anims[clip_name] = {"anim": anim, "length": anim.length, "tracks": tracks,
					"track_bones": track_bones, "track_types": track_types, "track_ids": track_ids}
			var globals := []
			var globals_inv: Array[Transform3D] = []
			var bone_parents := PackedInt32Array()
			var bone_rests: Array[Transform3D] = []
			var bone_rest_origins := PackedVector3Array()
			for bone in bones:
				var rest: Transform3D = bone.rest
				var parent_idx := int(bone.parent)
				var g: Transform3D = rest if parent_idx < 0 else (globals[parent_idx] as Transform3D) * rest
				globals.append(g)
				globals_inv.append(g.affine_inverse())
				bone_parents.append(parent_idx)
				bone_rests.append(rest)
				bone_rest_origins.append(rest.origin)
			found = {"bones": bones, "index": index, "anims": anims, "rest_globals": globals,
				"rest_globals_inv": globals_inv, "bone_parents": bone_parents,
				"bone_rests": bone_rests, "bone_rest_origins": bone_rest_origins}
		scene.free()
	_libraries[kind_name] = found
	return found


# Kinds whose body is a crew machine stand one up in setup(), and it plays itself.
static func has_machine(kind_name: String) -> bool:
	return MachineBody.built(kind_name)


static func stand_machine(kind_name: String, parent: Node3D, feet: float, yaw := 0.0) -> Node3D:
	return MachineBody.stand(kind_name, parent, feet, yaw)


static func seat(body: Node3D) -> Node:
	var kind_name := String(body.get("kind"))
	var pivot := body.get("reaction_pivot") as Node3D
	if not active() or pivot == null:
		return null
	var machine = body.get("machine")
	if machine != null:
		machine.seat(body)
		return machine
	if has_clips(kind_name):
		var found := library(kind_name)
		var clip_ready := not found.is_empty()
		var row: Dictionary = ROWS[kind_name]
		if clip_ready:
			for bone_name in row.parts:
				for part_spec in row.parts[bone_name]:
					if _resolve_part(pivot, part_spec) == null or not found.index.has(bone_name):
						clip_ready = false
						break
				if not clip_ready:
					break
		if clip_ready:
			var driver: Node = (load("res://src/presentation/enemy_clips.gd") as GDScript).new()
			driver.name = "EnemyClips"
			driver.kind = kind_name
			driver.enemy = body
			driver._is_char_body = body is CharacterBody3D
			driver._has_windup_run = body.has_method("windup_run")
			driver._has_strike_held = body.has_method("strike_held")
			driver._stride = float(row.get("stride", 2.0))
			driver.lib = found
			driver._build(pivot, row)
			pivot.add_child(driver)
			if body.has_signal("attack_phase"):
				body.connect("attack_phase", driver._on_attack_phase)
			return driver
	if has_procedural(kind_name):
		var proc_driver: Node = (load("res://src/presentation/enemy_clips.gd") as GDScript).new()
		proc_driver.name = "EnemyClips"
		proc_driver.kind = kind_name
		proc_driver.enemy = body
		proc_driver._is_char_body = body is CharacterBody3D
		proc_driver._has_windup_run = body.has_method("windup_run")
		proc_driver._procedural = true
		proc_driver._proc_row = PROCEDURAL_ROWS.get(kind_name, {})
		if proc_driver._proc_row.is_empty():
			proc_driver._proc_row = EnemyMotion.rig_motion(kind_name)
		proc_driver._stride = float(proc_driver._proc_row.get("stride", 1.8))
		proc_driver._build_procedural(pivot)
		pivot.add_child(proc_driver)
		if body.has_signal("attack_phase"):
			body.connect("attack_phase", proc_driver._on_attack_phase)
		return proc_driver
	return null


func _build_procedural(pivot: Node3D) -> void:
	var joint := Node3D.new()
	joint.name = JOINT_PREFIX + "Procedural"
	var moved: Array[Node3D] = []
	for child in pivot.get_children():
		if child is Node3D and not (child as Node3D).top_level:
			moved.append(child as Node3D)
	pivot.add_child(joint)
	var skeletons := {}
	for node in moved:
		if node is MeshInstance3D and not (node as MeshInstance3D).skeleton.is_empty():
			skeletons[node] = node.get_node_or_null((node as MeshInstance3D).skeleton)
	for node in moved:
		pivot.remove_child(node)
		joint.add_child(node)
	for node in skeletons:
		var skel: Node = skeletons[node]
		if skel != null and is_instance_valid(skel):
			(node as MeshInstance3D).skeleton = node.get_path_to(skel)
	_proc_joint = joint
	var spawn: Vector3 = enemy.global_position
	_idle_clock = float(absi(hash(Vector3i(spawn.round()))) % 101) / 101.0 * PROCEDURAL_IDLE_LENGTH


func _build(pivot: Node3D, row: Dictionary) -> void:
	_attack_plant = lib.index.get(row.get("attack_plant", ""), -1)
	_load_joints = WindupPoses.load_joints(kind, lib.index)
	var targets := {}
	for bone_name in row.parts:
		for part_spec in row.parts[bone_name]:
			var resolved := _resolve_part(pivot, part_spec)
			if resolved != null:
				targets[resolved] = int(lib.index[bone_name])
	for part in targets:
		var node := part as Node3D
		var ancestor := -1
		var offset := Vector3.ZERO
		var up := node.get_parent() as Node3D
		while up != null and up != pivot and up != enemy:
			offset += up.position
			if targets.has(up):
				ancestor = targets[up]
				break
			up = up.get_parent() as Node3D
		var skeleton: Node = null
		if node is MeshInstance3D and not (node as MeshInstance3D).skeleton.is_empty():
			skeleton = node.get_node_or_null((node as MeshInstance3D).skeleton)
		var parent := node.get_parent()
		var at := node.get_index()
		var joint := Node3D.new()
		joint.name = JOINT_PREFIX + String(node.name)
		parent.remove_child(node)
		parent.add_child(joint)
		parent.move_child(joint, at)
		joint.add_child(node)
		if skeleton != null:
			(node as MeshInstance3D).skeleton = node.get_path_to(skeleton)
		var has_offset := not offset.is_zero_approx()
		var shift := Transform3D(Basis.IDENTITY, offset)
		_joints.append({"joint": joint, "bone": int(targets[part]), "ancestor": ancestor,
			"offset": offset, "has_offset": has_offset, "shift": shift, "shift_inv": shift.affine_inverse()})
	for bone_name in row.get("bones", {}):
		var spec: Array = row.bones[bone_name]
		var skeleton := pivot.get_node_or_null(NodePath(String(spec[0]))) as Skeleton3D
		if skeleton == null or not lib.index.has(bone_name):
			continue
		var target := skeleton.find_bone(String(spec[1]))
		if target < 0:
			continue
		var channels := String(spec[2])
		_bones.append({"skeleton": skeleton, "target": target, "bone": int(lib.index[bone_name]), "channels": channels,
			"has_p": "p" in channels, "has_r": "r" in channels, "has_s": "s" in channels,
			"rest": skeleton.get_bone_rest(target)})
	var bone_count: int = lib.bones.size()
	_loc_pos.resize(bone_count)
	_loc_rot.resize(bone_count)
	_loc_scl.resize(bone_count)
	_globals.resize(bone_count)
	_deltas.resize(bone_count)
	for i in bone_count:
		_poses.append(lib.bones[i].rest)
		_loc_rot[i] = Quaternion.IDENTITY
		_loc_scl[i] = Vector3.ONE
		_globals[i] = Transform3D.IDENTITY
		_deltas[i] = Transform3D.IDENTITY
	var spawn: Vector3 = enemy.global_position
	var idle: Dictionary = lib.anims.get("idle", {})
	_idle_clock = float(absi(hash(Vector3i(spawn.round()))) % 101) / 101.0 * float(idle.get("length", 1.0))


func _on_attack_phase(facts: Dictionary) -> void:
	if String(facts.get("phase", "")) == "strike":
		_strike_age = 0.0


func hit() -> void:
	if clip in ["windup", "attack"] or _dying:
		return
	var hit_len := PROCEDURAL_HIT_LENGTH if _procedural else float(lib.anims.get("hit", {}).get("length", 0.3))
	if _hit_age < 0.0 or _hit_age > hit_len * 0.6:
		_hit_age = 0.0


func contact_held_s() -> float:
	return _contact_hold


func hold_contact(seconds: float) -> void:
	seconds = ContactHold.picture(seconds)
	if _dying or seconds <= 0.0 or clip in ["windup", "attack"] or EnemyMotion.motion_scale <= 0.0:
		return
	_contact_hold = seconds
	_contact_at = (get_parent() as Node3D).global_position
	_hit_age = 0.0


# A crew machine plays itself while it lives. Its last second is played here.
static func last_second(body: Node3D) -> Node:
	var pivot := body.get("reaction_pivot") as Node3D
	if not active() or pivot == null:
		return null
	var driver: Node = new()
	driver.name = "LastSecond"
	driver.kind = String(body.get("kind"))
	driver.enemy = body
	driver._machine = body.machine
	pivot.add_child(driver)
	return driver


var _land := Callable()


# `late` is how long ago the blow fell, for one that had to wait its turn.
func die(direction: Vector3, land := Callable(), wreck := {}, late := 0.0) -> bool:
	_land = land
	_wreck = wreck
	var pivot := get_parent() as Node3D
	var world := enemy.get_parent() if enemy != null else null
	var has_death: bool = _machine != null or _procedural or (not lib.is_empty() and lib.anims.has("death"))
	if _dying or not has_death or pivot == null or world == null:
		return false
	_stay = enemy.off_shift_facts() if enemy.has_method("off_shift_facts") else {}
	_detach_away_tools()
	_holder = Node3D.new()
	_holder.name = "DeathClip"
	world.add_child(_holder)
	_holder.global_transform = enemy.global_transform
	pivot.reparent(_holder)
	# Some rigs bind the collar or equipment beside the reaction pivot.
	# Carry each complete branch once, before the combat body is freed.
	for row in _joints:
		var branch: Node = row.joint
		if not enemy.is_ancestor_of(branch):
			continue
		while branch.get_parent() != enemy:
			branch = branch.get_parent()
		branch.reparent(_holder)
	_dying = true
	_death_direction = direction
	_death_age = late
	_split_at = EnemyMotion.split_time(kind)
	_contact_hold = ContactHold.picture(minf(ImpactLook.CONTACT.heavy.hold, _split_at * 0.68)) if EnemyMotion.motion_scale > 0.0 else 0.0
	_set_clip("death")
	return true


# Eases into a rest pose once and stops costing anything. What moves on a body
# that is beaten only hangs from it.
const REST_RATE := 0.5
const REST_EASE_S := 0.3


func _go_off_shift(speed: float) -> bool:
	_stay.velocity = _death_direction * clampf(speed * 0.4, 3.0, 9.0)
	_off_shift = OffShift.take(_holder, _stay)
	return _off_shift != null


# Its own parts. One that stays only loses what it hit with.
func _fall_into_parts(speed: float, tools := false) -> bool:
	return EnemyMotion.break_machine(_machine, kind, _holder.get_parent(), _death_direction, _land, speed, _wreck, tools) != null


const PAINT_OFF_S := 0.22


func _rest(delta: float) -> void:
	_resting += delta
	if _machine != null:
		if OffShift.loses_paint(kind):
			_machine.show_wear(minf(1.0, _resting / PAINT_OFF_S))
		if _resting >= PAINT_OFF_S and _off_shift != null:
			set_physics_process(false)
		return
	if _resting > REST_EASE_S:
		if _off_shift != null:
			set_physics_process(false)
		return
	_set_clip("idle")
	_idle_clock += delta * REST_RATE
	if _procedural:
		_sample_procedural("idle", fposmod(_idle_clock, PROCEDURAL_IDLE_LENGTH), 1.0)
	elif lib.anims.has("idle"):
		_sample("idle", fposmod(_idle_clock, float(lib.anims.idle.length)), 1.0)


# Everything the rig names beside its body comes off as itself: the hook, the
# fin, the disc. A model adds more by naming a node Loose_*.
func loose_parts() -> Array[Node3D]:
	var loose: Array[Node3D] = []
	var parts: Dictionary = ROWS.get(kind, {}).get("parts", {})
	for part_name in parts.keys().slice(1):
		for path in parts[part_name]:
			var node := _find_part(_holder, path)
			if node != null:
				loose.append(node)
	for node in _holder.find_children("Loose_*", "Node3D", true, false):
		loose.append(node)
	return loose


# A part by its row name here, or any node of the model by its own name.
func part_named(part_name: String) -> Node3D:
	var pivot := get_parent()
	for path in ROWS.get(kind, {}).get("parts", {}).get(part_name, [part_name]):
		var node := _find_part(pivot, path)
		if node != null:
			return node
	return null


# By node name alone, because a seated part no longer stands at the path of its
# row. A list holds the places one part may have; the first one found counts.
static func _find_part(under: Node, spec: Variant) -> Node3D:
	for path in spec if spec is Array else [spec]:
		var node := under.find_child(String(path).get_file(), true, false) as Node3D
		if node != null:
			return node
	return null


func follow_hulk(hulk: Dictionary) -> void:
	if not _dying:
		return
	# Combat owns the path that can still hit other enemies. Only the detached art rolls.
	_hulk = hulk
	# One that waited its turn has begun to fall. It turns over along its way over the ground.
	var velocity: Vector3 = hulk["vel"]
	velocity.y = 0.0
	_death_direction = velocity.normalized()
	_launch_height = clampf(velocity.length() * 0.11, 0.75, 3.2)
	_launch_from = _holder.global_position
	_launch_basis = _holder.global_basis
	_folded = 0.0
	_falls_to = Vector3.ZERO


const WHOLE_TURNS := 0.6
const SETTLES_S := 0.25
# A wreck that combat forgot must not hang in the air.
const WHOLE_MOST_S := 9.0


# One that is knocked over is whole anyway, and it has to go on falling.
func _stays_whole() -> bool:
	return _stay.is_empty() and not _split and _hulk.has("whole") and _whole_s < WHOLE_MOST_S


# Catch the artwork in recoil, then release into the split. The body
# and the damaging hulk keep following their ordinary physics paths.
func _recoil_time(age: float) -> float:
	var release := minf(_split_at, 0.135) if _dying else HIT_RELEASE
	if _contact_hold <= 0.0 or age >= release:
		return age
	var held := minf(0.022, _contact_hold * 0.5)
	return minf(age * 2.8, held) + (release - held) * smoothstep(_contact_hold, release, age)


# Which way such a machine falls: with the blow, and as much to the side of the ball's road on which it stands.
func _goes_down() -> Vector3:
	if _falls_to == Vector3.ZERO:
		var out := _death_direction.cross(Vector3.UP)
		# A freed ball cannot be put into a typed name, so it is asked about first.
		var ball := _launch_from - out
		if is_instance_valid(_stay.get("player")):
			var player: Node3D = _stay.get("player")
			ball = player.call("shown_position")
		var from := _launch_from - ball
		_falls_to = (_death_direction + out * (1.0 if from.dot(out) >= 0.0 else -1.0)).slide(Vector3.UP).normalized()
	return _falls_to


# How far the blow has tipped such a machine by the time it is let go, in radians.
const KNOCKED := 0.7


func _roll_hulk(progress: float) -> void:
	# A body that stays is too heavy to be tossed: it slides on its feet.
	var toss := EnemyMotion.motion_scale if _stay.is_empty() else 0.0
	var lift := 4.0 * progress * (1.0 - progress) * _launch_height * toss * (1.0 - smoothstep(0.0, 1.0, _settled))
	var turn := Basis(Vector3.UP.cross(_death_direction), TAU * (progress + _turned) * toss)
	var pivot := EnemyMotion.HULK_PIVOT
	var at: Vector3 = _hulk["at"]
	var release := minf(_split_at, 0.135)
	var gone := (at - _launch_from).dot(_death_direction)
	var share := smoothstep(_contact_hold, release, _death_age) if EnemyMotion.motion_scale > 0.0 and _death_age < release else 1.0
	var length := 2.0 * float(_hulk["radius"])
	var fold := Thunder.fold(gone, gone * share, length, _folded) if EnemyMotion.motion_scale > 0.0 else 0.0
	_folded = maxf(_folded, fold)
	if fold > 0.0:
		# The ball stays outside: the near side is where the blow has got to, the rest is squeezed up behind it.
		at -= _death_direction * fold * 0.5
		turn = squeezed(_death_direction, 1.0 - fold / length, fold * float(Thunder.FOLDS["lean"])) * turn
	else:
		at = _launch_from.lerp(at, share)
	if OffShift.struck_over(kind):
		# It goes over its own far edge, away from the blow and out of the ball's road.
		pivot = Vector3.DOWN * float(_stay.get("half_height", 0.0))
		turn = Basis(Vector3.UP.cross(_goes_down()), KNOCKED * clampf(inverse_lerp(_contact_hold, _split_at, _death_age), 0.0, 1.0) * EnemyMotion.motion_scale) * turn
	_holder.global_transform = Transform3D(turn * _launch_basis, at + Vector3.UP * lift + pivot - turn * pivot)


# Shorter along the blow, a little of that comes out sideways and up, and the top is left behind: the ball hits low.
static func squeezed(way: Vector3, along: float, lean: float) -> Basis:
	var out := 1.0 + (1.0 - along) * 0.2
	var grow := along - out
	return Basis(Vector3(out, 0.0, 0.0) + way * way.x * grow, Vector3(0.0, out, 0.0) + way * (way.y * grow - lean), Vector3(0.0, 0.0, out) + way * way.z * grow)


func _detach_away_tools() -> void:
	for row in _joints:
		for part in (row.joint as Node3D).get_children():
			if part is Node3D and (part as Node3D).top_level:
				(part as Node3D).visible = false
	if is_instance_valid(_proc_joint):
		for part in _proc_joint.get_children():
			if part is Node3D and (part as Node3D).top_level:
				(part as Node3D).visible = false
	var pivot := get_parent() as Node3D
	if pivot != null:
		for child in pivot.get_children():
			if child is Node3D and (child as Node3D).top_level:
				(child as Node3D).visible = false


var _horde_clip_accum := 0.0


func _physics_process(delta: float) -> void:
	_step_s = delta
	if _off_shift != null:
		_rest(delta)
		return
	if _dying:
		var speed := (_hulk["vel"] as Vector3).length() if not _hulk.is_empty() else 0.0
		var death_len := PROCEDURAL_DEATH_LENGTH if _procedural or _machine != null else float(lib.anims.death.length)
		_whole_s += delta
		if _stays_whole():
			# One the player has rung or thrown turns over slowly in one piece, and breaks up where it ends.
			_death_age = minf(_death_age, minf(_split_at, death_len) - delta * 2.0)
			_turned += delta * WHOLE_TURNS * EnemyMotion.motion_scale
			# Its toss is over once it rides, so it hangs in its ring and not above it.
			if _hulk.has("rides") or _hulk.has("thrown"):
				_settled = minf(1.0, _settled + delta / SETTLES_S)
		_death_age += delta
		var pose := _recoil_time(_death_age)
		if not _split:
			if _procedural:
				_sample_procedural("death", pose, 1.0)
			elif _machine == null:
				_sample("death", pose, 1.0)
		if not _hulk.is_empty():
			# The toss begins when the contact ends and catches nothing up, or it pops up half turned over.
			_roll_hulk(clampf((_death_age - _contact_hold) / (death_len - _contact_hold), 0.0, 1.0))
		if not _split and _death_age >= _split_at:
			_split = true
			if _stay.is_empty():
				if not _fall_into_parts(speed):
					_wreck["loose"] = loose_parts()
					EnemyMotion.scatter(_holder, kind, _death_direction, _land, speed, _wreck)
				_holder.hide()
			else:
				_resting = 0.0
				if not _fall_into_parts(0.0, true):
					EnemyMotion.scatter(_holder, kind, _death_direction, _land, 0.0, _wreck.merged({"shed": OffShift.shed(kind)}))
		if _split and not _stay.is_empty():
			_rest(delta)
		# A body that stays leaves the bowling line with its shell: off shift takes it aside.
		if _death_age >= death_len or (_split and (_hulk.is_empty() or not _stay.is_empty())):
			if not _stay.is_empty() and _go_off_shift(speed):
				_resting = maxf(_resting, 0.0)
				return
			if not _split:
				EnemyMotion.scatter(_holder, kind, _death_direction, _land, 0.0, _wreck)
			_holder.queue_free()
			set_physics_process(false)
		return
	if not is_instance_valid(enemy):
		return
	var horde_on := enemy.has_method("is_horde_throttled_clip") and bool(enemy.is_horde_throttled_clip())
	if not AppShell.headless() and not headless and horde_on and clip != "windup" and clip != "attack":
		_horde_clip_accum += delta
		var slot_id := int(enemy.lod_slot_id()) if enemy.has_method("lod_slot_id") else 0
		if ((Engine.get_physics_frames() + slot_id) & 1) != 0:
			return
		delta = _horde_clip_accum
		_step_s = delta
		_horde_clip_accum = 0.0
	else:
		_horde_clip_accum = 0.0
	var at := enemy.global_position
	if _last_at != Vector3.INF:
		_rolled += Vector2(at.x - _last_at.x, at.z - _last_at.z).length()
	_last_at = at
	_idle_clock += delta
	var prev_clip := clip
	var choice := _choose()
	_set_clip(String(choice[0]))
	clip_time = float(choice[1])
	if clip == "hit":
		if _contact_hold > 0.0:
			var pivot := get_parent() as Node3D
			pivot.global_position = _contact_at.lerp(enemy.global_position, smoothstep(_contact_hold, HIT_RELEASE, clip_time))
			if clip_time >= HIT_RELEASE:
				_contact_hold = 0.0
		clip_time = _recoil_time(clip_time)
	else:
		_contact_hold = 0.0
	var is_hard := clip == "windup" or clip == "attack" or clip == "hit" or clip == "death"
	var weight := 1.0 if is_hard else EnemyMotion.motion_scale
	var render_frame := Engine.get_process_frames()
	var skip_sample := not AppShell.headless() and not headless and not is_hard \
		and clip == prev_clip and _blend_left <= 0.0 and render_frame == _sampled_render_frame
	if not skip_sample:
		_sampled_render_frame = render_frame
		if _procedural:
			_sample_procedural(clip, clip_time, weight)
		else:
			_sample(clip, clip_time, weight)
	if _strike_age >= 0.0:
		_strike_age += delta
	if _hit_age >= 0.0:
		_hit_age += delta


func _choose() -> Array:
	var atk: Dictionary = enemy.get("_atk")
	if _procedural:
		if not atk.is_empty() and String(atk.phase) == "windup":
			_strike_age = -1.0
			_hit_age = -1.0
			var tele = atk.get("tele")
			var progress := float(tele.progress) if tele != null and is_instance_valid(tele) else float(atk.progress)
			var run: float = enemy.windup_run() if _has_windup_run else -1.0
			if run >= 0.0:
				progress = run
			return ["windup", clampf(progress, 0.0, 1.0)]
		if _strike_age >= 0.0:
			if _strike_age <= PROCEDURAL_ATTACK_LENGTH or not atk.is_empty():
				return ["attack", minf(_strike_age, PROCEDURAL_ATTACK_LENGTH)]
			_strike_age = -1.0
		if _hit_age >= 0.0:
			if _hit_age <= PROCEDURAL_HIT_LENGTH:
				return ["hit", _hit_age]
			_hit_age = -1.0
		var planar_p := Vector2(enemy.velocity.x, enemy.velocity.z).length() if _is_char_body else 0.0
		if planar_p > (MOVE_MIN * 0.6 if clip == "move" else MOVE_MIN):
			return ["move", fposmod(_rolled / _stride, 1.0) * PROCEDURAL_MOVE_LENGTH]
		return ["idle", fposmod(_idle_clock, PROCEDURAL_IDLE_LENGTH)]
	var anims: Dictionary = lib.anims
	if not atk.is_empty() and String(atk.phase) == TelegraphRecord.PHASE_STARTUP and anims.has("windup"):
		_strike_age = -1.0
		_hit_age = -1.0
		var tele = atk.get("tele")
		var progress := float(tele.progress) if tele != null and is_instance_valid(tele) else float(atk.progress)
		var run: float = enemy.windup_run() if _has_windup_run else -1.0
		if run >= 0.0:
			progress = run
		return ["windup", TelegraphRecord.phase_progress(progress, 1.0) * float(anims.windup.length)]
	if _has_strike_held and anims.has("attack") and enemy.strike_held():
		_strike_age = 0.0
		return ["attack", 0.0]
	if _strike_age >= 0.0 and anims.has("attack"):
		if _strike_age <= float(anims.attack.length) or not atk.is_empty():
			return ["attack", minf(_strike_age, float(anims.attack.length))]
		_strike_age = -1.0
	if _hit_age >= 0.0 and anims.has("hit"):
		if _hit_age <= float(anims.hit.length):
			return ["hit", _hit_age]
		_hit_age = -1.0
	var planar := Vector2(enemy.velocity.x, enemy.velocity.z).length() if _is_char_body else 0.0
	if planar > (MOVE_MIN * 0.6 if clip == "move" else MOVE_MIN) and anims.has("move"):
		return ["move", fposmod(_rolled / _stride, 1.0) * float(anims.move.length)]
	return ["idle", fposmod(_idle_clock, float(anims.idle.length)) if anims.has("idle") else 0.0]


func _set_clip(next: String) -> void:
	if next == clip:
		return
	if _procedural:
		_proc_from = _proc_pose
	else:
		_from = _poses.duplicate()
	_blend_s = BLENDS.get(next, BLEND)
	_blend_left = _blend_s
	_fresh = true
	_at_once.fill(0)
	clip = next


func _turn_between(a: Transform3D, b: Transform3D) -> float:
	return a.basis.get_rotation_quaternion().angle_to(b.basis.get_rotation_quaternion())


# Most of the way at first, then it settles without a stop.
func _blended() -> float:
	var left := _blend_left / _blend_s
	return 1.0 - left * left


func _sample_procedural(clip_name: String, seconds: float, weight: float) -> void:
	if not is_instance_valid(_proc_joint):
		return
	var target := _eval_procedural(clip_name, seconds)
	var pose := Transform3D.IDENTITY.interpolate_with(target, clampf(weight, 0.0, 1.0)) if weight < 1.0 else target
	var mix := 1.0
	if _blend_left > 0.0:
		_blend_left = maxf(0.0, _blend_left - _step_s)
		mix = _blended()
	if mix < 1.0:
		pose = _proc_from.interpolate_with(pose, mix)
	_proc_pose = pose
	_proc_joint.transform = pose


static func _squash_basis(pitch_deg: float, roll_deg: float, yaw_deg: float, h: float) -> Basis:
	var safe_h := clampf(h, 0.5, 1.45)
	var w := 1.0 / sqrt(safe_h)
	var turn := Basis(Vector3.UP, deg_to_rad(yaw_deg)) \
		* Basis(Vector3.BACK, deg_to_rad(roll_deg)) \
		* Basis(Vector3.RIGHT, deg_to_rad(pitch_deg))
	return turn * Basis.from_scale(Vector3(w, safe_h, w))


func _eval_procedural(clip_name: String, seconds: float) -> Transform3D:
	var scale_m := EnemyMotion.motion_scale
	match clip_name:
		"idle":
			var ph := TAU * fposmod(seconds / PROCEDURAL_IDLE_LENGTH, 1.0)
			var s := sin(ph)
			var c := cos(ph)
			match String(_proc_row.get("idle", "breathe")):
				"hover":
					return Transform3D(_squash_basis(3.2 * s, 4.5 * c, 0.0, 1.0 + 0.03 * s), Vector3(0.03 * c, 0.06 * s, 0.0))
				"sway":
					return Transform3D(_squash_basis(2.0 * c, 4.2 * s, 2.5 * s, 1.0 + 0.025 * absf(s)), Vector3(0.0, 0.02 * absf(s), 0.0))
				"tick":
					var step_v := float(int(fposmod(seconds / PROCEDURAL_IDLE_LENGTH, 1.0) * 4.0) % 2)
					return Transform3D(_squash_basis(2.5 * (step_v - 0.5), 0.0, 3.0 * s, 1.0 + 0.03 * step_v), Vector3(0.0, 0.025 * step_v, 0.0))
				"bob":
					return Transform3D(_squash_basis(3.0 * s, 2.5 * c, 0.0, 1.0 + 0.04 * s), Vector3(0.0, 0.04 * absf(s), 0.0))
				_:
					return Transform3D(_squash_basis(2.4 * s, 1.8 * c, 0.0, 1.0 + 0.045 * s * s), Vector3(0.0, 0.02 * s * s, 0.0))
		"move":
			var ph := TAU * fposmod(seconds / PROCEDURAL_MOVE_LENGTH, 1.0)
			var s := sin(ph)
			var c := cos(ph)
			match String(_proc_row.get("move", "waddle")):
				"bank":
					return Transform3D(_squash_basis(-6.0 + 3.0 * s, 9.0 * c, 3.5 * s, 1.0 + 0.03 * s), Vector3(0.0, 0.07 * s, 0.0))
				"stomp":
					var lift := absf(s)
					return Transform3D(_squash_basis(-4.5 * lift, 6.5 * s, 3.0 * s, 1.0 - 0.05 * (1.0 - lift)), Vector3(0.0, 0.075 * lift, 0.0))
				"skitter":
					return Transform3D(_squash_basis(-5.0 + 4.0 * c, 7.5 * s, 5.0 * c, 1.0 + 0.04 * absf(s)), Vector3(0.0, 0.05 * absf(s), 0.0))
				"hover":
					return Transform3D(_squash_basis(-7.0, 5.0 * s, 0.0, 1.0 + 0.02 * c), Vector3(0.0, 0.06 * s, 0.0))
				_:
					return Transform3D(_squash_basis(-4.0, 6.0 * s, 4.0 * s, 1.0 + 0.035 * absf(s)), Vector3(0.0, 0.055 * absf(s), 0.0))
		"windup":
			var p := clampf(seconds, 0.0, 1.0)
			var lean := 1.0 - (1.0 - p) * (1.0 - p)
			var w: Array = _proc_row.get("wind", [10.0, 0.0, 0.0, 0.90, 2.5])
			var shiver := 0.0
			if p > 0.72 and scale_m > 0.0:
				shiver = float(w[4]) * ((p - 0.72) / 0.28) * sin(TAU * 13.0 * _idle_clock) * scale_m
			var h := lerpf(1.0, float(w[3]), lean * maxf(scale_m, 0.35))
			return Transform3D(_squash_basis(float(w[0]) * lean + shiver, float(w[1]) * lean, float(w[2]) * lean, h),
				Vector3(0.0, -0.08 * (1.0 - h), 0.0))
		"attack":
			var a: Array = _proc_row.get("attack", [-12.0, 0.0, 0.0, 1.12])
			var w: Array = _proc_row.get("wind", [10.0, 0.0, 0.0, 0.90, 2.5])
			var snap := 0.05
			var t := clampf(seconds / PROCEDURAL_ATTACK_LENGTH, 0.0, 1.0)
			if seconds < snap:
				var k := seconds / snap
				var h := lerpf(float(w[3]), float(a[3]), k)
				return Transform3D(_squash_basis(lerpf(float(w[0]), float(a[0]), k), lerpf(float(w[1]), float(a[1]), k),
					lerpf(float(w[2]), float(a[2]), k), h), Vector3.ZERO)
			var e := clampf((seconds - snap) / (PROCEDURAL_ATTACK_LENGTH - snap), 0.0, 1.0)
			var settle := (1.0 - e * e * (3.0 - 2.0 * e)) - 0.14 * sin(PI * e) * (1.0 - e)
			var h_rel := lerpf(1.0, float(a[3]), settle)
			return Transform3D(_squash_basis(float(a[0]) * settle, float(a[1]) * settle, float(a[2]) * settle, h_rel),
				Vector3(0.0, 0.04 * (1.0 - t) * maxf(scale_m, 0.25), 0.0))
		"hit":
			var u := clampf(seconds / PROCEDURAL_HIT_LENGTH, 0.0, 1.0)
			var k := (u / 0.18) if u < 0.18 else (1.0 - smoothstep(0.18, 1.0, u))
			var amp := maxf(scale_m, 0.25)
			return Transform3D(_squash_basis(-16.0 * k * amp, 9.0 * k * amp, 0.0, lerpf(1.0, 0.86, k * amp)),
				Vector3(0.0, -0.05 * k * amp, -0.10 * k * amp))
		"death":
			var d := clampf(seconds / PROCEDURAL_DEATH_LENGTH, 0.0, 1.0)
			var ease_d := d * d * (3.0 - 2.0 * d)
			var style := String(_proc_row.get("death", "collapse"))
			match style:
				"spin_down":
					var spin_deg := 300.0 * d * d
					return Transform3D(_squash_basis(26.0 * ease_d, 24.0 * sin(d * TAU), spin_deg, lerpf(1.0, 0.78, ease_d)),
						Vector3(0.0, -0.22 * ease_d, 0.0))
				"pop":
					var swell := 1.0 + 0.26 * sin(minf(d * 1.3, 1.0) * PI * 0.65) - 0.35 * maxf(0.0, d - 0.65) / 0.35
					return Transform3D(_squash_basis(-10.0 * ease_d, 8.0 * sin(d * TAU * 2.0), 0.0, swell),
						Vector3(0.0, 0.12 * sin(d * PI), 0.0))
				"scatter":
					return Transform3D(_squash_basis(-42.0 * ease_d, 18.0 * ease_d, 28.0 * ease_d, lerpf(1.0, 0.82, ease_d)),
						Vector3(0.0, 0.08 * sin(d * PI), -0.18 * ease_d))
				_:
					var shudder := 4.0 * sin(d * TAU * 4.0) * (1.0 - d) * scale_m
					return Transform3D(_squash_basis(62.0 * ease_d + shudder, 14.0 * ease_d, 0.0, lerpf(1.0, 0.60, ease_d)),
						Vector3(0.0, -0.34 * ease_d, 0.0))
	return Transform3D.IDENTITY


func _sample(clip_name: String, seconds: float, weight: float) -> void:
	var entry: Dictionary = lib.anims.get(clip_name, {})
	var bone_rests: Array[Transform3D] = lib.bone_rests
	var rest_origins: PackedVector3Array = lib.bone_rest_origins
	var count := bone_rests.size()
	for i in count:
		_loc_pos[i] = rest_origins[i]
		_loc_rot[i] = Quaternion.IDENTITY
		_loc_scl[i] = Vector3.ONE
	if not entry.is_empty():
		var anim: Animation = entry.anim
		var t := clampf(seconds, 0.0, float(entry.length))
		var tb: PackedInt32Array = entry.track_bones
		var tt: PackedInt32Array = entry.track_types
		var ti: PackedInt32Array = entry.track_ids
		for k in tb.size():
			match tt[k]:
				Animation.TYPE_POSITION_3D:
					_loc_pos[tb[k]] = anim.position_track_interpolate(ti[k], t)
				Animation.TYPE_ROTATION_3D:
					_loc_rot[tb[k]] = anim.rotation_track_interpolate(ti[k], t)
				Animation.TYPE_SCALE_3D:
					_loc_scl[tb[k]] = anim.scale_track_interpolate(ti[k], t)
		for joint in _load_joints:
			joint.apply(clip_name, t / float(entry.length), EnemyMotion.motion_scale, _loc_pos, _loc_rot)
	if _attack_plant >= 0 and clip_name == "attack":
		_loc_pos[_attack_plant].y = maxf(_loc_pos[_attack_plant].y, rest_origins[_attack_plant].y)
	var mix := 1.0
	if _blend_left > 0.0:
		_blend_left = maxf(0.0, _blend_left - _step_s)
		mix = _blended()
	var blending := mix < 1.0
	var fresh_blow := blending and clip_name == "attack" and _fresh
	_fresh = false
	var _sized := _at_once.resize(count)
	var weighted := weight < 1.0
	for i in count:
		var scl := _loc_scl[i]
		var b := Basis(_loc_rot[i])
		if scl != Vector3.ONE:
			b = b.scaled(scl)
		var pose := Transform3D(b, _loc_pos[i])
		if weighted:
			pose = bone_rests[i].interpolate_with(pose, weight)
		if fresh_blow and i < _from.size():
			_at_once[i] = int(_turn_between(_from[i], pose) < JUMP)
		if blending and i < _from.size() and _at_once[i] == 0:
			pose = (_from[i] as Transform3D).interpolate_with(pose, mix)
		_poses[i] = pose
	_apply()


func _apply() -> void:
	var bone_parents: PackedInt32Array = lib.bone_parents
	var rest_inv: Array[Transform3D] = lib.rest_globals_inv
	var count := bone_parents.size()
	for i in count:
		var parent := bone_parents[i]
		var pose: Transform3D = _poses[i]
		var global: Transform3D = pose if parent < 0 else _globals[parent] * pose
		_globals[i] = global
		_deltas[i] = global * rest_inv[i]
	for row in _joints:
		var delta: Transform3D = _deltas[int(row.bone)]
		var anc := int(row.ancestor)
		if anc >= 0:
			delta = _deltas[anc].affine_inverse() * delta
		if row.has_offset:
			(row.joint as Node3D).transform = (row.shift_inv as Transform3D) * delta * (row.shift as Transform3D)
		else:
			(row.joint as Node3D).transform = delta
	if _bones.is_empty():
		return
	var bone_rests: Array[Transform3D] = lib.bone_rests
	for row in _bones:
		var skeleton: Skeleton3D = row.skeleton
		if not is_instance_valid(skeleton):
			continue
		var bone_i := int(row.bone)
		var pose: Transform3D = _poses[bone_i]
		var rest: Transform3D = bone_rests[bone_i]
		if row.has_p:
			skeleton.set_bone_pose_position(row.target, (row.rest as Transform3D).origin + pose.origin - rest.origin)
		if row.has_r:
			skeleton.set_bone_pose_rotation(row.target, pose.basis.get_rotation_quaternion())
		if row.has_s:
			skeleton.set_bone_pose_scale(row.target, pose.basis.get_scale())


func is_procedural() -> bool:
	return _procedural


func owns_bone(skeleton: Skeleton3D, target_bone: int) -> bool:
	if _procedural or skeleton == null or target_bone < 0:
		return false
	for row in _bones:
		if row.skeleton == skeleton and int(row.target) == target_bone:
			return true
	return false


func state() -> Dictionary:
	return {"clip": clip, "time": clip_time, "dying": _dying}
