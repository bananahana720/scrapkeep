extends RefCounted

const GameEvents := preload("res://src/core/game_events.gd")
const BuffLedger := preload("res://src/core/buff_ledger.gd")
const StageDefs := preload("res://src/core/stage_defs.gd")
const RunState := preload("res://src/core/run_state.gd")
const Tuning := preload("res://src/movement/tuning.gd")
const PlayerBall := preload("res://src/movement/player_ball.gd")
const ChaseCamera := preload("res://src/movement/chase_camera.gd")
const DeepBeat := preload("res://src/core/deep_beat.gd")
const WorkTick := preload("res://src/core/work_tick.gd")
const RunLamps := preload("res://src/core/run_lamps.gd")
const ParkGiven := preload("res://src/core/park_given.gd")
const BallCarry := preload("res://src/core/ball_carry.gd")

# Every blast of the player's that can break something. Who stands in a park hears it here.
signal blast(at: Vector3, radius: float)

var carry := BallCarry.new()
var buffs: BuffLedger = BuffLedger.new():
	set(value):
		if buffs != null and buffs != value:
			buffs.bind_events(null)
		buffs = value
		if buffs != null and is_instance_valid(events):
			buffs.bind_events(events)
		if is_instance_valid(player) and player.get("abilities") != null and player.abilities.has_method("bind_buffs"):
			player.abilities.bind_buffs(buffs)
var events: GameEvents:
	set(value):
		events = value
		if buffs != null:
			buffs.bind_events(value if is_instance_valid(value) else null)
		if is_instance_valid(value):
			carry.follow(value)
var run: RunState
var tuning: Tuning
var player: PlayerBall:
	set(value):
		if is_instance_valid(player) and player != value and player.get("abilities") != null and player.abilities.has_method("bind_buffs"):
			player.abilities.bind_buffs(null)
		player = value
		if is_instance_valid(value) and value.get("abilities") != null and value.abilities.has_method("bind_buffs"):
			value.abilities.bind_buffs(buffs)
		if is_instance_valid(value):
			value.carried_by = carry.carried
var camera: ChaseCamera
var flow: Node:
	set(value):
		flow = value
		carry.watch_dam(value)
var terrain: RefCounted
var spawner: Node
var build: Node
var codex: Node
var run_log: Node
var profile: RefCounted
var progress: Node
var boss: Node
# Everybody peaceful who answers the ball (neighbours.gd). showing() while they hold up something it should read.
var neighbours: Node
var lunch: RefCounted
var stages = StageDefs
var root: Node3D
var destructibles: Node
# Told of every stretch a shot of the player's has flown. Unset while no park stands.
var shot_passed: Callable
# The light half of a horde has no bodies, so every blow with a middle and a reach tells it (at, radius), and every shot
# (from, to, wide, most) -> how many it met. Unset while there is no horde to hit.
var crowd_struck: Callable
var crowd_shot: Callable
var rng := RandomNumberGenerator.new()
var calm := false
var screen_busy: Node
var deep_beat := DeepBeat.new()
var work_tick := WorkTick.new()
var lamps := RunLamps.new()
var given := ParkGiven.new()
# Who speaks when (moment_watch.gd): notice() a moment, claim_sound() before a wordless sound,
# freed() when a cage opens, hush() to have everybody quiet for a scene.
var lines: Node
var dev := false
# Whether the machines wait for the beat of the music. A test that steps a machine by hand moves no music.
var on_beat := true

var _hit_stop: Callable


func _init(hit_stop_impl := Callable()) -> void:
	_hit_stop = hit_stop_impl


func build_module() -> Node:
	return build


# Told in every step, so the picture can follow a fight and the player's shots (fight_framing.gd).
func tell_camera(playing: bool) -> void:
	var fights: bool = playing and screen_busy != null and screen_busy.call(&"fighting")
	camera.follow_fight(playing and player.intent.fire_held, fights)


func aim_origin() -> Vector3:
	return camera.aim_origin()


func aim_forward() -> Vector3:
	return camera.aim_forward()


func heading() -> Vector3:
	return -camera.yaw_basis().z if camera != null else Vector3.FORWARD


func can_spawn() -> bool:
	return spawner != null and spawner.has_method("spawn_enemy")


func break_props(at: Vector3, radius: float, source: String, by_hand := true) -> void:
	if by_hand:
		blast.emit(at, radius)
	if destructibles != null and is_instance_valid(destructibles):
		destructibles.on_blast(at, radius, source, 1, run.heft_class() if run != null else -1)
	strike_crowd(at, radius)


## A blow against the horde's light machines alone, for one that breaks nothing else.
func strike_crowd(at: Vector3, radius: float) -> void:
	if crowd_struck.is_valid():
		crowd_struck.call(at, radius)


func hit_stop(seconds: float) -> void:
	if _hit_stop.is_valid():
		_hit_stop.call(seconds)
