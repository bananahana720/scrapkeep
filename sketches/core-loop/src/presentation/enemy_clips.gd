extends Node

const AppShell := preload("res://src/core/app_shell.gd")
const EnemyMotion := preload("res://src/presentation/enemy_motion.gd")


const DIR := "res://assets/models/world_one/clips/"
const DIR_W2 := "res://assets/models/world_two/clips/"
const DIR_W3 := "res://assets/models/world_three/clips/"
const W2_CLIP_KINDS := ["burrower", "drill_crew", "lamp_swarm", "pit_jaw", "prop_crew"]
const W3_CLIP_KINDS := ["line_cutter", "anchor_crew", "kite_drone", "ballast_heavy", "gap_net"]
const CLIPS := ["idle", "move", "windup", "attack", "hit", "death"]
const HARD := ["windup", "attack", "hit", "death"]
const BLEND := 0.15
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
	"lobber": {"stride": 1.6, "parts": {"body": ["LobberBody"], "barrel": ["LobberBody/LobberBarrel"], "bulb": ["LobberBulb"]}},
	"mag_trapper": {"stride": 1.8, "parts": {"cart": ["MagTrapperBody/Cart"], "stack": ["MagTrapperBody/MagStack"]}},
	"plated_brute": {"stride": 1.5, "parts": {"body": ["BruteBody", "BrutePlates"]},
		"bones": {"feet": ["Skeleton3D", "BruteFeet", "prs"], "pad_l": ["Skeleton3D", "SlamPadLeft", "rs"],
			"pad_r": ["Skeleton3D", "SlamPadRight", "rs"]}},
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
	# World 1 Special / Structure enemies (forged Blender skeletal clip libraries)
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
		"hand": [["enemy_foreman/Foreman/ForemanRig/Skeleton3D/ForemanHand", "ForemanHand"]],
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
	# World 2 Dig enemies (forged Blender skeletal clip libraries)
	"burrower": {"stride": 1.8, "parts": {"body": ["BurrowBody"]}},
	"drill_crew": {"stride": 1.6, "parts": {"body": ["DrillCrewBody"], "bit": ["DrillBit"], "plate": ["DrillPlate"]}},
	"lamp_swarm": {"stride": 1.8, "parts": {"body": ["enemy_lamp_swarm/LampSwarm/LampCrewBody"], "rig": ["enemy_lamp_swarm/LampSwarm/LampRig"]}},
	"pit_jaw": {"stride": 1.6, "parts": {"frame": ["PitJawFrame"], "jaw_a": ["PitJawA"], "jaw_b": ["PitJawB"]}},
	"prop_crew": {"stride": 1.6, "parts": {"body": ["PropCrewBody"], "shore": ["PropShore"]}},
	# World 3 Highdraft enemies (forged Blender skeletal clip libraries)
	"line_cutter": {"stride": 2.0, "parts": {"body": ["CutterCrewBody"], "arm": ["ThrowArm"], "disc": ["CutterDisc"]}},
	"anchor_crew": {"stride": 1.6, "parts": {"body": ["AnchorCrewBody", "AnchorWorkingTools"], "reel": ["DeckReel"]},
		"bones": {"head": ["Skeleton3D", "AnchorHead", "rs"], "clutch": ["Skeleton3D", "WinchClutch", "rs"]}},
	"kite_drone": {"stride": 2.4, "parts": {"pod": ["KiteCrewPod", "KiteSail"], "chin": ["DiveChin"]},
		"bones": {"wing_l": ["Skeleton3D", "KiteWingLeft", "rs"], "wing_r": ["Skeleton3D", "KiteWingRight", "rs"]}},
	"ballast_heavy": {"stride": 1.5, "parts": {"body": ["BallastBody"], "brakes": ["BallastBrakes"]}},
	"gap_net": {"stride": 1.8, "parts": {"post": ["GapNetPost"], "batten": ["GapNetBatten"]}},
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
var _blend_left := 0.0
var _idle_clock := 0.0
var _rolled := 0.0
var _last_at := Vector3.INF
var _strike_age := -1.0
var _hit_age := -1.0
var _dying := false
var _death_age := 0.0
var _death_direction := Vector3.ZERO
var _holder: Node3D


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
	return DIR + clips_id + "_clips.glb"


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
	return PROCEDURAL_ROWS.has(kind_name)


static func supports_kind(kind_name: String) -> bool:
	return has_clips(kind_name) or has_procedural(kind_name)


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
				for t in anim.get_track_count():
					var bone_name := String(anim.track_get_path(t).get_concatenated_subnames())
					if index.has(bone_name):
						tracks.append([int(index[bone_name]), anim.track_get_type(t), t])
				anims[clip_name] = {"anim": anim, "length": anim.length, "tracks": tracks}
			var globals := []
			for bone in bones:
				var rest: Transform3D = bone.rest
				globals.append(rest if int(bone.parent) < 0 else (globals[int(bone.parent)] as Transform3D) * rest)
			found = {"bones": bones, "index": index, "anims": anims, "rest_globals": globals}
		scene.free()
	_libraries[kind_name] = found
	return found


static func seat(body: Node3D) -> Node:
	var kind_name := String(body.get("kind"))
	var pivot := body.get("reaction_pivot") as Node3D
	if not active() or pivot == null:
		return null
	if has_clips(kind_name):
		var found := library(kind_name)
		if found.is_empty():
			return null
		var row: Dictionary = ROWS[kind_name]
		for bone_name in row.parts:
			for part_spec in row.parts[bone_name]:
				if _resolve_part(pivot, part_spec) == null or not found.index.has(bone_name):
					return null
		var driver: Node = (load("res://src/presentation/enemy_clips.gd") as GDScript).new()
		driver.name = "EnemyClips"
		driver.kind = kind_name
		driver.enemy = body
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
		proc_driver._procedural = true
		proc_driver._proc_row = PROCEDURAL_ROWS[kind_name]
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
		while up != null and up != pivot:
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
		_joints.append({"joint": joint, "bone": targets[part], "ancestor": ancestor, "offset": offset})
	for bone_name in row.get("bones", {}):
		var spec: Array = row.bones[bone_name]
		var skeleton := pivot.get_node_or_null(NodePath(String(spec[0]))) as Skeleton3D
		if skeleton == null or not lib.index.has(bone_name):
			continue
		var target := skeleton.find_bone(String(spec[1]))
		if target < 0:
			continue
		_bones.append({"skeleton": skeleton, "target": target, "bone": int(lib.index[bone_name]), "channels": String(spec[2]),
			"rest": skeleton.get_bone_rest(target)})
	for i in lib.bones.size():
		_poses.append(lib.bones[i].rest)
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


var _land := Callable()


func die(direction: Vector3, land := Callable()) -> bool:
	_land = land
	var pivot := get_parent() as Node3D
	var world := enemy.get_parent() if enemy != null else null
	var has_death: bool = _procedural or (not lib.is_empty() and lib.anims.has("death"))
	if _dying or not has_death or pivot == null or world == null:
		return false
	_detach_away_tools()
	_holder = Node3D.new()
	_holder.name = "DeathClip"
	world.add_child(_holder)
	_holder.global_transform = enemy.global_transform
	var keep := pivot.global_transform
	pivot.get_parent().remove_child(pivot)
	_holder.add_child(pivot)
	pivot.global_transform = keep
	_dying = true
	_death_direction = direction
	_death_age = 0.0
	_set_clip("death")
	return true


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


func _physics_process(delta: float) -> void:
	if _dying:
		var death_len := PROCEDURAL_DEATH_LENGTH if _procedural else float(lib.anims.death.length)
		if _procedural:
			_sample_procedural("death", _death_age, 1.0)
		else:
			_sample("death", _death_age, 1.0)
		_death_age += delta
		if _death_age >= death_len:
			EnemyMotion.scatter(_holder, kind, _death_direction, _land)
			_holder.queue_free()
			set_physics_process(false)
		return
	if not is_instance_valid(enemy):
		return
	var at := enemy.global_position
	if _last_at != Vector3.INF:
		_rolled += Vector2(at.x - _last_at.x, at.z - _last_at.z).length()
	_last_at = at
	_idle_clock += delta
	var choice := _choose()
	_set_clip(String(choice[0]))
	clip_time = float(choice[1])
	var weight := 1.0 if clip in HARD else EnemyMotion.motion_scale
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
			var run: float = enemy.windup_run() if enemy.has_method("windup_run") else -1.0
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
		var planar_p := Vector2(enemy.velocity.x, enemy.velocity.z).length() if enemy is CharacterBody3D else 0.0
		if planar_p > (MOVE_MIN * 0.6 if clip == "move" else MOVE_MIN):
			var stride_p := float(_proc_row.get("stride", 1.8))
			return ["move", fposmod(_rolled / stride_p, 1.0) * PROCEDURAL_MOVE_LENGTH]
		return ["idle", fposmod(_idle_clock, PROCEDURAL_IDLE_LENGTH)]
	var anims: Dictionary = lib.anims
	if not atk.is_empty() and String(atk.phase) == "windup" and anims.has("windup"):
		_strike_age = -1.0
		_hit_age = -1.0
		var tele = atk.get("tele")
		var progress := float(tele.progress) if tele != null and is_instance_valid(tele) else float(atk.progress)
		var run: float = enemy.windup_run() if enemy.has_method("windup_run") else -1.0
		if run >= 0.0:
			progress = run
		return ["windup", clampf(progress, 0.0, 1.0) * float(anims.windup.length)]
	if _strike_age >= 0.0 and anims.has("attack"):
		if _strike_age <= float(anims.attack.length) or not atk.is_empty():
			return ["attack", minf(_strike_age, float(anims.attack.length))]
		_strike_age = -1.0
	if _hit_age >= 0.0 and anims.has("hit"):
		if _hit_age <= float(anims.hit.length):
			return ["hit", _hit_age]
		_hit_age = -1.0
	var planar := Vector2(enemy.velocity.x, enemy.velocity.z).length() if enemy is CharacterBody3D else 0.0
	if planar > (MOVE_MIN * 0.6 if clip == "move" else MOVE_MIN) and anims.has("move"):
		var stride := float(ROWS[kind].get("stride", 2.0))
		return ["move", fposmod(_rolled / stride, 1.0) * float(anims.move.length)]
	return ["idle", fposmod(_idle_clock, float(anims.idle.length)) if anims.has("idle") else 0.0]


func _set_clip(next: String) -> void:
	if next == clip:
		return
	if _procedural:
		_proc_from = _proc_pose
	else:
		_from = _poses.duplicate()
	_blend_left = 0.0 if next in HARD else BLEND
	clip = next


func _sample_procedural(clip_name: String, seconds: float, weight: float) -> void:
	if not is_instance_valid(_proc_joint):
		return
	var target := _eval_procedural(clip_name, seconds)
	var pose := Transform3D.IDENTITY.interpolate_with(target, clampf(weight, 0.0, 1.0)) if weight < 1.0 else target
	var mix := 1.0
	if _blend_left > 0.0:
		_blend_left = maxf(0.0, _blend_left - get_physics_process_delta_time())
		mix = 1.0 - _blend_left / BLEND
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
	var bones: Array = lib.bones
	var local: Array = []
	for bone in bones:
		local.append([(bone.rest as Transform3D).origin, Quaternion.IDENTITY, Vector3.ONE])
	if not entry.is_empty():
		var anim: Animation = entry.anim
		var t := clampf(seconds, 0.0, float(entry.length))
		for track in entry.tracks:
			match int(track[1]):
				Animation.TYPE_POSITION_3D:
					local[track[0]][0] = anim.position_track_interpolate(track[2], t)
				Animation.TYPE_ROTATION_3D:
					local[track[0]][1] = anim.rotation_track_interpolate(track[2], t)
				Animation.TYPE_SCALE_3D:
					local[track[0]][2] = anim.scale_track_interpolate(track[2], t)
	var mix := 1.0
	if _blend_left > 0.0:
		_blend_left = maxf(0.0, _blend_left - get_physics_process_delta_time())
		mix = 1.0 - _blend_left / BLEND
	for i in bones.size():
		var rest: Transform3D = bones[i].rest
		var pose := Transform3D(Basis(local[i][1]) * Basis.from_scale(local[i][2]), local[i][0])
		if weight < 1.0:
			pose = rest.interpolate_with(pose, weight)
		if mix < 1.0 and i < _from.size():
			pose = (_from[i] as Transform3D).interpolate_with(pose, mix)
		_poses[i] = pose
	_apply()


func _apply() -> void:
	var bones: Array = lib.bones
	var deltas := []
	var globals := []
	for i in bones.size():
		var parent := int(bones[i].parent)
		var global: Transform3D = _poses[i] if parent < 0 else (globals[parent] as Transform3D) * (_poses[i] as Transform3D)
		globals.append(global)
		deltas.append(global * (lib.rest_globals[i] as Transform3D).affine_inverse())
	for row in _joints:
		var delta: Transform3D = deltas[row.bone]
		if int(row.ancestor) >= 0:
			delta = (deltas[row.ancestor] as Transform3D).affine_inverse() * delta
		var shift := Transform3D(Basis.IDENTITY, row.offset)
		(row.joint as Node3D).transform = shift.affine_inverse() * delta * shift
	for row in _bones:
		var skeleton: Skeleton3D = row.skeleton
		if not is_instance_valid(skeleton):
			continue
		var pose: Transform3D = _poses[row.bone]
		var rest: Transform3D = lib.bones[row.bone].rest
		var channels: String = row.channels
		if "p" in channels:
			skeleton.set_bone_pose_position(row.target, (row.rest as Transform3D).origin + pose.origin - rest.origin)
		if "r" in channels:
			skeleton.set_bone_pose_rotation(row.target, pose.basis.get_rotation_quaternion())
		if "s" in channels:
			skeleton.set_bone_pose_scale(row.target, pose.basis.get_scale())


func state() -> Dictionary:
	return {"clip": clip, "time": clip_time, "dying": _dying}
